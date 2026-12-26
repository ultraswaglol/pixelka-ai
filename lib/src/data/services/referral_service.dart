import 'dart:async';
import 'dart:convert';
import 'package:ai_chat/src/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'auth_service.dart';

class ReferralData {
  final String referralLink;
  final String referralCode;
  final int balance;

  ReferralData({
    required this.referralLink,
    required this.referralCode,
    required this.balance,
  });

  factory ReferralData.fromJson(Map<String, dynamic> json) {
    return ReferralData(
      referralLink: json['referral_link'] ?? 'Ошибка загрузки ссылки',
      referralCode: json['referral_code'] ?? 'Ошибка',
      balance: json['balance'] ?? 0,
    );
  }
}

class ReferralService extends ChangeNotifier {
  AuthService _authService;
  ReferralData? _referralData;
  bool _isLoading = true;
  String? _error;

  ReferralData? get referralData => _referralData;
  bool get isLoading => _isLoading;
  String? get error => _error;

  final String _referralUrl = AppConfig.referralUrl;
  final String _applyReferralUrl = AppConfig.applyReferralUrl;

  ReferralService(this._authService) {
    _authService.addListener(_onAuthServiceChanged);
    _onAuthServiceChanged();
  }

  void updateDependencies(AuthService newAuthService) {
    _authService.removeListener(_onAuthServiceChanged);
    _authService = newAuthService;
    _authService.addListener(_onAuthServiceChanged);
    _onAuthServiceChanged();
  }

  void _onAuthServiceChanged() {
    if (_authService.userId != null) {
      fetchReferralData();
    }
  }

  Future<void> fetchReferralData() async {
    if (_authService.userId == null) return;

    if (!_isLoading) {
      _isLoading = true;
      notifyListeners();
    }
    _error = null;

    const int maxRetries = 3;
    const Duration retryDelay = Duration(seconds: 2);

    for (int i = 0; i < maxRetries; i++) {
      try {
        final authHeader = await AuthService.ensureAuthorizationHeader();
        final response = await http
            .post(
              Uri.parse(_referralUrl),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': ?authHeader,
              },
              body: json.encode({'userId': _authService.userId}),
            )
            .timeout(const Duration(seconds: 15));

        if (response.statusCode == 200) {
          _referralData = ReferralData.fromJson(json.decode(response.body));
          _error = null;
          break;
        } else {
          _error =
              "Ошибка сервера: ${response.statusCode}. Попытка ${i + 1} из $maxRetries";
        }
      } catch (e) {
        _error = "Ошибка сети. Попытка ${i + 1} из $maxRetries";
      }

      if (i < maxRetries - 1) {
        await Future.delayed(retryDelay);
      }
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<Map<String, dynamic>> applyReferralCode(String code) async {
    if (_authService.userId == null) {
      return {'status': 'error', 'message': 'Пользователь не авторизован.'};
    }
    if (_applyReferralUrl == 'URL_NOT_FOUND') {
      return {
        'status': 'error',
        'message': 'URL для применения кода не найден.'
      };
    }

    _isLoading = true;
    notifyListeners();

    try {
      final authHeader = await AuthService.ensureAuthorizationHeader();
      final response = await http.post(
        Uri.parse(_applyReferralUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': ?authHeader,
        },
        body: json.encode({
          'userId': _authService.userId,
          'referralCode': code,
        }),
      );

      final result = json.decode(response.body);
      final isError = result['status'] == 'error';

      if (!isError) {
        await fetchReferralData();
      }
      return result;
    } catch (e) {
      return {'status': 'error', 'message': 'Ошибка сети.'};
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _authService.removeListener(_onAuthServiceChanged);
    super.dispose();
  }
}
