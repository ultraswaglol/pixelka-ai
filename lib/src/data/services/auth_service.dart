import 'dart:convert';
import 'package:ai_chat/src/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

class AuthService extends ChangeNotifier {
  final _storage = const FlutterSecureStorage();
  final _uuid = const Uuid();

  static const _keyUserId = 'user_id';
  static const _keyJwtToken = 'pixelka_jwt_token';
  static const _keyAccountId = 'pixelka_account_id';
  static const _keyConnectionCode = 'connection_code';
  static const _keyTermsAccepted = 'terms_accepted';

  static AuthService? _instance;
  static String? _activeJwt;
  static Future<String?>? _inflightAuth;

  String? _userId;
  String? _accountId;
  String? _connectionCode;
  bool _telegramLinked = false;
  bool _isLoading = true;
  bool _isConnectionCodeLoading = false;
  bool _hasAcceptedTerms = false;

  String? get userId => _userId;
  String? get accountId => _accountId;
  String? get jwtToken => _activeJwt;
  String? get connectionCode => _connectionCode;
  bool get telegramLinked => _telegramLinked;
  bool get isLoading => _isLoading;
  bool get isConnectionCodeLoading => _isConnectionCodeLoading;
  bool get hasAcceptedTerms => _hasAcceptedTerms;

  /// Synchronous best-effort Authorization header (`Bearer <jwt>` or fallback static token).
  static String? get authorizationHeader {
    final jwt = _activeJwt;
    if (jwt != null && jwt.isNotEmpty) {
      return 'Bearer $jwt';
    }
    final fallback = AppConfig.apiToken;
    if (fallback.isNotEmpty) {
      return fallback.startsWith('Bearer ') ? fallback : 'Bearer $fallback';
    }
    return null;
  }

  /// Ensures a valid JWT is loaded/fetched before protected requests.
  static Future<String?> ensureAuthorizationHeader({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _activeJwt != null && _activeJwt!.isNotEmpty) {
      return 'Bearer $_activeJwt';
    }
    final inst = _instance;
    if (inst != null) {
      await inst.ensureJwtAuthenticated(forceRefresh: forceRefresh);
    }
    return authorizationHeader;
  }

  AuthService() {
    _instance = this;
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    _isLoading = true;
    notifyListeners();

    _userId = await _storage.read(key: _keyUserId);
    bool isNewUser = false;
    if (_userId == null || _userId!.isEmpty) {
      final newUserId = _uuid.v4();
      await _storage.write(key: _keyUserId, value: newUserId);
      _userId = newUserId;
      isNewUser = true;
      debugPrint('AuthService: Created new device ID: $_userId');
    } else {
      debugPrint('AuthService: Loaded existing device ID: $_userId');
    }

    _accountId = await _storage.read(key: _keyAccountId);
    _activeJwt = await _storage.read(key: _keyJwtToken);

    final termsAcceptedString = await _storage.read(key: _keyTermsAccepted);
    _hasAcceptedTerms = (termsAcceptedString == 'true');

    // Obtain/refresh HS256 JWT from pixelka_core (/api/v1/auth/device)
    await ensureJwtAuthenticated(forceRefresh: _activeJwt == null);

    _connectionCode = await _storage.read(key: _keyConnectionCode);
    if (isNewUser ||
        _connectionCode == null ||
        _connectionCode!.startsWith('LOCAL-') ||
        _connectionCode!.startsWith('Ошибка')) {
      try {
        await _fetchAndSaveConnectionCode();
      } catch (e) {
        debugPrint('AuthService: Initial link code fetch error: $e');
      }
    }

    _isLoading = false;
    notifyListeners();
    debugPrint('AuthService: Initial data loading complete (account=$_accountId).');
  }

  Future<String?> ensureJwtAuthenticated({bool forceRefresh = false}) {
    if (!forceRefresh && _activeJwt != null && _activeJwt!.isNotEmpty) {
      return Future.value(_activeJwt);
    }
    if (_inflightAuth != null) return _inflightAuth!;

    final future = _authenticateDevice();
    _inflightAuth = future;
    future.whenComplete(() {
      if (_inflightAuth == future) {
        _inflightAuth = null;
      }
    });
    return future;
  }

  Future<String?> _authenticateDevice() async {
    final deviceId = _userId ?? await _storage.read(key: _keyUserId);
    if (deviceId == null || deviceId.isEmpty) return null;

    try {
      final response = await http
          .post(
            Uri.parse(AppConfig.deviceAuthUrl),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'device_id': deviceId}),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final token = data['token']?.toString();
        final accId = data['account_id']?.toString();
        final tgLinked = data['telegram_linked'] == true;

        if (token != null && token.isNotEmpty) {
          _activeJwt = token;
          await _storage.write(key: _keyJwtToken, value: token);
        }
        if (accId != null && accId.isNotEmpty) {
          _accountId = accId;
          await _storage.write(key: _keyAccountId, value: accId);
        }
        _telegramLinked = tgLinked;
        notifyListeners();
        debugPrint('AuthService: JWT authenticated (account=$_accountId, tg=$_telegramLinked)');
        return _activeJwt;
      } else {
        debugPrint('AuthService: Device auth HTTP ${response.statusCode}: ${response.body}');
      }
    } catch (e) {
      debugPrint('AuthService: Device auth network error: $e');
    }
    return _activeJwt;
  }

  Future<void> _fetchAndSaveConnectionCode() async {
    if (_userId == null) return;

    final authHeader = await ensureAuthorizationHeader();
    String? newCode;
    try {
      final response = await http
          .post(
            Uri.parse(AppConfig.linkCodeUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': ?authHeader,
            },
            body: json.encode({'userId': _userId}),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        newCode = (data['code'] ?? data['connection_code'])?.toString();
        debugPrint('AuthService: Fetched link code: $newCode');
      } else if (response.statusCode == 401) {
        // Retry once with refreshed JWT
        final refreshed = await ensureAuthorizationHeader(forceRefresh: true);
        if (refreshed != null) {
          final retry = await http
              .post(
                Uri.parse(AppConfig.linkCodeUrl),
                headers: {
                  'Content-Type': 'application/json',
                  'Authorization': refreshed,
                },
                body: json.encode({'userId': _userId}),
              )
              .timeout(const Duration(seconds: 12));
          if (retry.statusCode == 200) {
            final data = json.decode(retry.body) as Map<String, dynamic>;
            newCode = (data['code'] ?? data['connection_code'])?.toString();
          }
        }
      } else {
        debugPrint('AuthService: Link code error HTTP ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('AuthService: Network error fetching link code: $e');
    }

    if (newCode != null && newCode.isNotEmpty) {
      _connectionCode = newCode;
      await _storage.write(key: _keyConnectionCode, value: newCode);
    }
  }

  Future<void> refreshConnectionCode() async {
    _isConnectionCodeLoading = true;
    notifyListeners();

    try {
      await _fetchAndSaveConnectionCode();
    } finally {
      _isConnectionCodeLoading = false;
      notifyListeners();
    }
  }

  Future<void> acceptTerms() async {
    if (_hasAcceptedTerms) return;
    _hasAcceptedTerms = true;
    await _storage.write(key: _keyTermsAccepted, value: 'true');
    debugPrint('AuthService: Terms accepted and saved.');
    notifyListeners();
  }
}
