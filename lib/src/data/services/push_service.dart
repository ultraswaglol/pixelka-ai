import 'dart:convert';
import 'dart:io';

import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/data/services/api_endpoint_manager.dart';
import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:ai_chat/src/data/services/notification_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

class PushService {
  static final PushService _instance = PushService._internal();
  factory PushService() => _instance;
  PushService._internal();

  bool _initialized = false;
  bool _available = false;
  String? _lastRegisteredToken;
  String? _lastRegisteredAccountId;

  bool get isAvailable => _available;

  bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> init() async {
    if (_initialized || !_isMobile) return;
    _initialized = true;

    try {
      await Firebase.initializeApp();
      _available = true;
    } catch (e) {
      // Expected when google-services.json has not been added yet
      debugPrint('PushService: Firebase not configured ($e)');
      _available = false;
      return;
    }

    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
        registerCurrentToken(explicitToken: newToken);
      });

      await registerCurrentToken();
    } catch (e) {
      debugPrint('PushService: Messaging setup error: $e');
    }
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    final title = message.notification?.title ?? 'Напоминание от Пиксельки';
    final body = message.notification?.body ?? message.data['text']?.toString() ?? '';
    if (body.isEmpty) return;

    try {
      final notifService = NotificationService();
      await notifService.init();
      final id = int.tryParse(message.data['reminder_id']?.toString() ?? '') ??
          (DateTime.now().millisecondsSinceEpoch % 100000);
      await notifService.flutterLocalNotificationsPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'pixelka_reminders_channel',
            'Напоминания Пиксельки',
            channelDescription: 'Ваши запланированные напоминания',
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
      );
    } catch (e) {
      debugPrint('PushService: Foreground notification error: $e');
    }
  }

  Future<void> registerCurrentToken({
    String? explicitToken,
    String? accountId,
  }) async {
    if (!_available || !_isMobile) return;
    try {
      final token = explicitToken ?? await FirebaseMessaging.instance.getToken();
      if (token == null || token.length < 16) return;

      if (_lastRegisteredToken == token &&
          accountId != null &&
          _lastRegisteredAccountId == accountId) {
        return;
      }

      final authHeader = await AuthService.ensureAuthorizationHeader();
      if (authHeader == null) return;

      final resp = await ApiEndpointManager.instance.runHttp(
        (uri) => http.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': authHeader,
          },
          body: json.encode({
            'token': token,
            'platform': Platform.isIOS ? 'ios' : 'android',
          }),
        ),
        Uri.parse(AppConfig.pushRegisterUrl),
        primaryTimeout: const Duration(seconds: 10),
        fallbackTimeout: const Duration(seconds: 10),
      );

      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body);
        if (decoded is Map && decoded['fallback'] == true) {
          // Don't cache registration so primary gets the token once it recovers.
          return;
        }
        _lastRegisteredToken = token;
        _lastRegisteredAccountId = accountId;
        debugPrint('PushService: FCM token registered');
      }
    } catch (e) {
      debugPrint('PushService: Token registration failed: $e');
    }
  }
}
