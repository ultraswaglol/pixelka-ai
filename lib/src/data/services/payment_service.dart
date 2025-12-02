import 'dart:convert';
import 'package:ai_chat/src/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'auth_service.dart';

class PaymentService extends ChangeNotifier {
  AuthService _authService;
  bool _isLoading = false;
  String? _error;

  bool get isLoading => _isLoading;
  String? get error => _error;

  final String _paymentUrl = AppConfig.paymentUrl;
  final String _resetLimitPaymentUrl = AppConfig.resetLimitPaymentUrl;
  final String _apiToken = AppConfig.apiToken;

  PaymentService(this._authService);

  void updateDependencies(AuthService newAuthService) {
    if (_authService != newAuthService) {
      _authService = newAuthService;
    }
  }

  Future<String?> createPaymentLink() async {
    _isLoading = true;
    _error = null;
    Future.microtask(() => notifyListeners());

    try {
      if (_authService.userId == null || _paymentUrl == 'URL_NOT_FOUND') {
        _error = "UserID или URL для оплаты подписки не найдены.";
        debugPrint("PaymentService: $_error");
        return null;
      }
      debugPrint(
          "PaymentService: Creating SUBSCRIPTION payment link for user ${_authService.userId}");

      final response = await http
          .post(
            Uri.parse(_paymentUrl),
            headers: {
              'Content-Type': 'application/json',
              if (_apiToken.isNotEmpty) 'Authorization': _apiToken,
            },
            body: json.encode({'userId': _authService.userId}),
          )
          .timeout(const Duration(seconds: 20));

      debugPrint(
          "PaymentService: Subscription link response status: ${response.statusCode}");

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final paymentURL = data['paymentURL'];
        if (paymentURL != null &&
            paymentURL is String &&
            paymentURL.isNotEmpty) {
          debugPrint("PaymentService: Subscription link created: $paymentURL");
          return paymentURL;
        } else {
          _error =
              "Сервер вернул некорректный ответ для ссылки на оплату подписки.";
          debugPrint("PaymentService: $_error | Data: $data");
          return null;
        }
      } else {
        _error =
            "Ошибка сервера при создании ссылки на подписку: ${response.statusCode}";
        debugPrint("PaymentService: $_error | Body: ${response.body}");
        return null;
      }
    } catch (e) {
      debugPrint("PaymentService createPaymentLink error: $e");
      _error = "Сетевая ошибка при создании ссылки на подписку.";
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> createResetLimitLink() async {
    _isLoading = true;
    _error = null;
    Future.microtask(() => notifyListeners());

    try {
      if (_authService.userId == null ||
          _resetLimitPaymentUrl == 'URL_NOT_FOUND') {
        _error = "UserID или URL для оплаты сброса лимита не найдены.";
        debugPrint("PaymentService: $_error");
        return null;
      }
      debugPrint(
          "PaymentService: Creating RESET LIMIT payment link for user ${_authService.userId}");

      final response = await http
          .post(
            Uri.parse(_resetLimitPaymentUrl),
            headers: {
              'Content-Type': 'application/json',
              if (_apiToken.isNotEmpty) 'Authorization': _apiToken,
            },
            body: json.encode({'userId': _authService.userId}),
          )
          .timeout(const Duration(seconds: 20));
      debugPrint(
          "PaymentService: Reset limit link response status: ${response.statusCode}");

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final paymentURL = data['paymentURL'];
        if (paymentURL != null &&
            paymentURL is String &&
            paymentURL.isNotEmpty) {
          debugPrint("PaymentService: Reset limit link created: $paymentURL");
          return paymentURL;
        } else {
          _error =
              "Сервер вернул некорректный ответ для ссылки на сброс лимита.";
          debugPrint("PaymentService: $_error | Data: $data");
          return null;
        }
      } else {
        _error =
            "Ошибка сервера при создании ссылки на сброс лимита: ${response.statusCode}";
        debugPrint("PaymentService: $_error | Body: ${response.body}");
        return null;
      }
    } catch (e) {
      debugPrint("PaymentService createResetLimitLink error: $e");
      _error = "Сетевая ошибка при создании ссылки на сброс лимита.";
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
