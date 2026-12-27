import 'dart:convert';

import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/data/services/ads/pixelka_ad_manager.dart';
import 'package:ai_chat/src/data/services/analytics_service.dart';
import 'package:ai_chat/src/data/services/api_endpoint_manager.dart';
import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class DailyQuota {
  final int dailyLimit;
  final int bonusToday;
  final int totalLimit;
  final int usedToday;
  final int remaining;
  final int imageCost;
  final int rewardBonus;
  final DateTime? resetsAt;

  const DailyQuota({
    this.dailyLimit = 20,
    this.bonusToday = 0,
    this.totalLimit = 20,
    this.usedToday = 0,
    this.remaining = 20,
    this.imageCost = 3,
    this.rewardBonus = 20,
    this.resetsAt,
  });

  bool get isExhausted => remaining <= 0;

  double get progress {
    if (totalLimit <= 0) return 0;
    return (remaining / totalLimit).clamp(0.0, 1.0);
  }

  factory DailyQuota.fromJson(Map<String, dynamic> json) {
    final dailyLimit = (json['daily_limit'] as num?)?.toInt() ?? 20;
    final bonusToday = (json['bonus_today'] as num?)?.toInt() ?? 0;
    final totalLimit =
        (json['total_limit'] as num?)?.toInt() ?? (dailyLimit + bonusToday);
    final usedToday = (json['used_today'] as num?)?.toInt() ?? 0;
    final remaining = (json['remaining'] as num?)?.toInt() ??
        (totalLimit - usedToday).clamp(0, totalLimit);
    final imageCost = (json['image_cost'] as num?)?.toInt() ?? 3;
    final rewardBonus = (json['reward_bonus'] as num?)?.toInt() ?? 20;
    final rawResets = json['resets_at']?.toString();
    return DailyQuota(
      dailyLimit: dailyLimit,
      bonusToday: bonusToday,
      totalLimit: totalLimit,
      usedToday: usedToday,
      remaining: remaining,
      imageCost: imageCost,
      rewardBonus: rewardBonus,
      resetsAt: rawResets != null ? DateTime.tryParse(rawResets) : null,
    );
  }
}

enum QuotaClaimResult {
  success,
  dismissed,
  adNotAvailable,
  unsupportedPlatform,
  networkError,
}

class QuotaService extends ChangeNotifier {
  DailyQuota _quota = const DailyQuota();
  bool _hasLoaded = false;
  bool _isLoading = false;
  bool _isClaimingReward = false;
  String? _error;

  DailyQuota get quota => _quota;
  bool get hasLoaded => _hasLoaded;
  bool get isLoading => _isLoading;
  bool get isClaimingReward => _isClaimingReward;
  String? get error => _error;
  bool get isExhausted => _hasLoaded && _quota.isExhausted;

  bool get isMobileQuotaPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<Map<String, String>> _headers({bool jsonBody = false}) async {
    final auth = await AuthService.ensureAuthorizationHeader();
    return {
      if (jsonBody) 'Content-Type': 'application/json',
      'Authorization': ?auth,
    };
  }

  void updateFromJson(Map<String, dynamic> json) {
    _quota = DailyQuota.fromJson(json);
    _hasLoaded = true;
    _error = null;
    notifyListeners();
  }

  void applyOptimisticDecrement([int cost = 1]) {
    if (!_hasLoaded || !isMobileQuotaPlatform) return;
    final nextRemaining = (_quota.remaining - cost).clamp(0, _quota.totalLimit);
    final nextUsed = _quota.usedToday + cost;
    _quota = DailyQuota(
      dailyLimit: _quota.dailyLimit,
      bonusToday: _quota.bonusToday,
      totalLimit: _quota.totalLimit,
      usedToday: nextUsed,
      remaining: nextRemaining,
      imageCost: _quota.imageCost,
      rewardBonus: _quota.rewardBonus,
      resetsAt: _quota.resetsAt,
    );
    notifyListeners();
  }

  Future<void> refresh({String? userId}) async {
    final baseUrl = AppConfig.quotaUrl;
    if (baseUrl == 'URL_NOT_FOUND') return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final headers = await _headers();
      var uri = Uri.parse(baseUrl);
      if (userId != null && userId.isNotEmpty) {
        uri = uri.replace(queryParameters: {'userId': userId});
      }
      final resp = await ApiEndpointManager.instance.runHttp(
        (u) => http.get(u, headers: headers),
        uri,
        primaryTimeout: const Duration(seconds: 10),
        fallbackTimeout: const Duration(seconds: 10),
      );
      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body);
        if (decoded is Map<String, dynamic>) {
          _quota = DailyQuota.fromJson(decoded);
          _hasLoaded = true;
        }
      } else {
        _error = 'Не удалось загрузить лимит (${resp.statusCode})';
      }
    } catch (e) {
      debugPrint('[QuotaService] refresh error: $e');
      _error = 'Не удалось обновить лимит';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<QuotaClaimResult> claimAdReward({
    String? userId,
    String placement = 'profile_quota_card',
  }) async {
    if (_isClaimingReward) return QuotaClaimResult.adNotAvailable;

    _isClaimingReward = true;
    _error = null;
    notifyListeners();

    try {
      final adStatus =
          await PixelkaAdManager.instance.showRewardedAd(placement: placement);
      switch (adStatus) {
        case RewardedAdStatus.unsupportedPlatform:
          return QuotaClaimResult.unsupportedPlatform;
        case RewardedAdStatus.dismissedWithoutReward:
          return QuotaClaimResult.dismissed;
        case RewardedAdStatus.notAvailable:
          return QuotaClaimResult.adNotAvailable;
        case RewardedAdStatus.rewarded:
          break;
      }

      final rewardUrl = AppConfig.adRewardUrl;
      if (rewardUrl == 'URL_NOT_FOUND') {
        return QuotaClaimResult.networkError;
      }

      final headers = await _headers(jsonBody: true);
      final body = json.encode({
        'userId': userId ?? '',
        'bonus': _quota.rewardBonus,
      });

      final resp = await ApiEndpointManager.instance.runHttp(
        (u) => http.post(u, headers: headers, body: body),
        Uri.parse(rewardUrl),
        primaryTimeout: const Duration(seconds: 12),
        fallbackTimeout: const Duration(seconds: 12),
      );

      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body);
        if (decoded is Map<String, dynamic> &&
            decoded['quota'] is Map<String, dynamic>) {
          _quota = DailyQuota.fromJson(
              Map<String, dynamic>.from(decoded['quota'] as Map));
          _hasLoaded = true;
        } else {
          await refresh(userId: userId);
        }
        AnalyticsService.instance.trackAdRewardEarned(
          placement: placement,
          bonusRequests: _quota.rewardBonus,
        );
        return QuotaClaimResult.success;
      }
      return QuotaClaimResult.networkError;
    } catch (e) {
      debugPrint('[QuotaService] claimAdReward error: $e');
      return QuotaClaimResult.networkError;
    } finally {
      _isClaimingReward = false;
      notifyListeners();
    }
  }
}
