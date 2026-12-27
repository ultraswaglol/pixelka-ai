import 'dart:async';
import 'dart:convert';

import 'package:ai_chat/src/config/app_config.dart';
import 'package:appmetrica_plugin/appmetrica_plugin.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

class AnalyticsService {
  AnalyticsService._();

  static final AnalyticsService instance = AnalyticsService._();

  bool _isInitialized = false;

  bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> initialize() async {
    if (_isInitialized || !isSupportedPlatform) return;

    final apiKey = AppConfig.appMetricaKey.trim();
    if (apiKey.isEmpty || apiKey == 'URL_NOT_FOUND') {
      debugPrint('[AnalyticsService] AppMetrica API key is missing in .env');
      return;
    }

    try {
      await AppMetrica.activate(
        AppMetricaConfig(
          apiKey,
          logs: kDebugMode,
          crashReporting: true,
          flutterCrashReporting: true,
          sessionsAutoTrackingEnabled: true,
          appOpenTrackingEnabled: true,
          locationTracking: false,
        ),
      );
      _isInitialized = true;
      track('app_open');
    } catch (e) {
      debugPrint('[AnalyticsService] init failed: $e');
    }
  }

  void track(String eventName, [Map<String, Object>? params]) {
    if (!_isInitialized || !isSupportedPlatform) return;
    unawaited(_reportSafe(eventName, params));
  }

  Future<void> _reportSafe(
    String eventName,
    Map<String, Object>? params,
  ) async {
    try {
      if (params == null || params.isEmpty) {
        await AppMetrica.reportEvent(eventName);
      } else {
        await AppMetrica.reportEventWithMap(eventName, params);
      }
    } catch (e) {
      debugPrint('[AnalyticsService] report($eventName) failed: $e');
    }
  }

  void trackAdShown({
    required String adType,
    required String placement,
  }) {
    track('ad_shown', {
      'ad_type': adType,
      'placement': placement,
    });
  }

  void trackAdFailed({
    required String adType,
    required String placement,
    required String reason,
  }) {
    track('ad_failed', {
      'ad_type': adType,
      'placement': placement,
      'reason': reason,
    });
  }

  void trackAdRewardEarned({
    required String placement,
    required int bonusRequests,
  }) {
    track('ad_reward_earned', {
      'placement': placement,
      'bonus_requests': bonusRequests,
    });
  }

  static AppMetricaAdRevenue? parseYandexImpressionJson(
    String rawJson, {
    required AppMetricaAdType adType,
    required String adUnitId,
    required String placementName,
  }) {
    if (rawJson.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;

      final revenueRaw =
          decoded['revenueUSD'] ?? decoded['revenue'] ?? decoded['value'];
      if (revenueRaw == null) return null;

      final decimalVal = Decimal.tryParse(revenueRaw.toString());
      if (decimalVal == null || decimalVal < Decimal.zero) return null;

      final currency = (decoded['currency'] as String?)?.trim();
      final resolvedCurrency =
          (currency != null && currency.isNotEmpty) ? currency : 'USD';
      final precision = (decoded['precision'] as String?) ?? 'estimated';

      String networkName = 'Yandex Mobile Ads';
      final networkObj = decoded['network'];
      if (networkObj is Map<String, dynamic> && networkObj['name'] is String) {
        networkName = networkObj['name'] as String;
      } else if (decoded['networkName'] is String) {
        networkName = decoded['networkName'] as String;
      }

      return AppMetricaAdRevenue(
        adRevenue: decimalVal,
        currency: resolvedCurrency,
        adType: adType,
        adNetwork: networkName,
        adUnitId: adUnitId,
        adPlacementName: placementName,
        precision: precision,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> reportYandexAdImpression({
    required String rawImpressionJson,
    required AppMetricaAdType adType,
    required String adUnitId,
    required String placementName,
  }) async {
    track('ad_impression', {
      'ad_type': adType.name,
      'placement': placementName,
      'ad_unit_id': adUnitId,
    });
    if (!_isInitialized || !isSupportedPlatform) return;

    final revenue = parseYandexImpressionJson(
      rawImpressionJson,
      adType: adType,
      adUnitId: adUnitId,
      placementName: placementName,
    );
    if (revenue == null) return;

    try {
      await AppMetrica.reportAdRevenue(revenue);
    } catch (e) {
      debugPrint('[AnalyticsService] reportAdRevenue failed: $e');
    }
  }
}
