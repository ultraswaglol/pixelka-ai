import 'dart:async';

import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/data/services/ads/ad_service.dart';
import 'package:ai_chat/src/data/services/ads/interstitial_policy.dart';
import 'package:ai_chat/src/data/services/analytics_service.dart';
import 'package:appmetrica_plugin/appmetrica_plugin.dart';
import 'package:flutter/foundation.dart';

enum RewardedAdStatus {
  rewarded,
  dismissedWithoutReward,
  notAvailable,
  unsupportedPlatform,
}

/// Единый менеджер рекламы РСЯ для Pixelka AI (Interstitial + Rewarded, без AppOpen и баннеров).
///
/// Соблюдает стандарт высокого Show Rate и eCPM:
/// - Никакой холодной предзагрузки в [initialize].
/// - Rewarded грузится строго по запросу пользователя.
/// - Interstitial предзагружается лениво только когда политика [InterstitialPolicy.canPreload]
///   подтверждает, что показ произойдёт на следующем действии.
/// - Exponential backoff (10s -> 30s -> 60s) на ошибки загрузки.
/// - Единый мьютекс [_isFullscreenShowing], safety timeout и обязательный `ad.destroy()`.
/// - Передача AdRevenue из `onAdImpression` в AppMetrica.
class PixelkaAdManager {
  PixelkaAdManager._();

  static final PixelkaAdManager instance = PixelkaAdManager._();

  final InterstitialPolicy policy = InterstitialPolicy();

  bool _isInitialized = false;
  Future<void>? _initFuture;

  InterstitialAdLoader? _interstitialLoader;
  RewardedAdLoader? _rewardedLoader;

  InterstitialAd? _interstitialAd;
  bool _isLoadingInterstitial = false;
  bool _isFullscreenShowing = false;

  int _interstitialFailStreak = 0;
  DateTime? _nextInterstitialRetryAt;

  bool get isSupportedPlatform =>
      AppConfig.adsEnabled &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get isInterstitialReady => _interstitialAd != null;
  bool get isFullscreenShowing => _isFullscreenShowing;

  String get _interstitialUnitId => AppConfig.interstitialAdId.trim();
  String get _rewardedUnitId => AppConfig.rewardedAdUnitId.trim();

  bool _isValidUnitId(String id) => id.isNotEmpty && id != 'URL_NOT_FOUND';

  Future<void> initialize() {
    if (!isSupportedPlatform) return Future.value();
    _initFuture ??= _initializeInternal();
    return _initFuture!;
  }

  Future<void> _initializeInternal() async {
    try {
      await policy.load();
      await YandexAds.initialize();
      await YandexAds.setUserConsent(true);
      _interstitialLoader = InterstitialAdLoader();
      _rewardedLoader = RewardedAdLoader();
      _isInitialized = true;
      debugPrint('[PixelkaAdManager] Yandex Mobile Ads initialized');
    } catch (e) {
      debugPrint('[PixelkaAdManager] init failed: $e');
      _initFuture = null;
    }
  }

  Duration _retryDelayForStreak(int streak) {
    if (streak <= 1) return const Duration(seconds: 10);
    if (streak == 2) return const Duration(seconds: 30);
    return const Duration(seconds: 60);
  }

  /// Вызывается при отправке сообщения пользователем.
  void onUserMessageSent() {
    policy.recordMessageSent();
  }

  /// Ленивая предзагрузка Interstitial строго перед моментом, когда он понадобится.
  void prepareInterstitialIfEligible() {
    if (!isSupportedPlatform || !_isInitialized || _isFullscreenShowing) return;
    if (_interstitialAd != null || _isLoadingInterstitial) return;
    if (!_isValidUnitId(_interstitialUnitId)) return;
    if (!policy.canPreload()) return;

    if (_nextInterstitialRetryAt != null &&
        DateTime.now().isBefore(_nextInterstitialRetryAt!)) {
      return;
    }

    unawaited(_loadInterstitial());
  }

  Future<void> _loadInterstitial() async {
    final loader = _interstitialLoader;
    if (loader == null || _isLoadingInterstitial || _interstitialAd != null) {
      return;
    }

    _isLoadingInterstitial = true;
    try {
      final ad = await loader.loadAd(
        adRequest: AdRequest(adUnitId: _interstitialUnitId),
      );
      _interstitialAd = ad;
      _interstitialFailStreak = 0;
      _nextInterstitialRetryAt = null;
      debugPrint('[PixelkaAdManager] Interstitial preloaded');
    } catch (e) {
      _interstitialFailStreak++;
      _nextInterstitialRetryAt =
          DateTime.now().add(_retryDelayForStreak(_interstitialFailStreak));
      debugPrint('[PixelkaAdManager] Interstitial load failed: $e');
      AnalyticsService.instance.trackAdFailed(
        adType: 'interstitial',
        placement: 'preload',
        reason: e.toString(),
      );
    } finally {
      _isLoadingInterstitial = false;
    }
  }

  /// Показывает уже загруженный Interstitial, если выполнены все условия политики.
  /// Никогда не заставляет пользователя ждать сеть (fail-silent).
  Future<bool> maybeShowInterstitial({
    String placement = 'chat_interstitial',
  }) async {
    if (!isSupportedPlatform || !_isInitialized || _isFullscreenShowing) {
      return false;
    }
    if (!policy.canShow()) return false;

    final ad = _interstitialAd;
    if (ad == null) {
      return false;
    }

    _interstitialAd = null;
    _isFullscreenShowing = true;
    final completer = Completer<bool>();
    Timer? safetyTimer;

    void finish(bool shown) {
      safetyTimer?.cancel();
      if (!completer.isCompleted) {
        completer.complete(shown);
      }
    }

    try {
      await ad.setAdEventListener(
        eventListener: InterstitialAdEventListener(
          onAdShown: () {
            policy.markInterstitialShown();
            AnalyticsService.instance.trackAdShown(
              adType: 'interstitial',
              placement: placement,
            );
          },
          onAdImpression: (impressionData) {
            final raw = impressionData.getRawData();
            if (raw != null && raw.isNotEmpty) {
              unawaited(
                AnalyticsService.instance.reportYandexAdImpression(
                  rawImpressionJson: raw,
                  adType: AppMetricaAdType.interstitial,
                  adUnitId: _interstitialUnitId,
                  placementName: placement,
                ),
              );
            }
          },
          onAdDismissed: () {
            finish(true);
          },
          onAdFailedToShow: (error) {
            debugPrint(
                '[PixelkaAdManager] Interstitial show failed: ${error.description}');
            AnalyticsService.instance.trackAdFailed(
              adType: 'interstitial',
              placement: placement,
              reason: error.description,
            );
            finish(false);
          },
        ),
      );

      safetyTimer = Timer(const Duration(seconds: 75), () {
        debugPrint('[PixelkaAdManager] Interstitial safety timeout');
        finish(false);
      });

      await ad.show();
      return await completer.future;
    } catch (e) {
      debugPrint('[PixelkaAdManager] Interstitial exception: $e');
      AnalyticsService.instance.trackAdFailed(
        adType: 'interstitial',
        placement: placement,
        reason: e.toString(),
      );
      finish(false);
      return false;
    } finally {
      safetyTimer?.cancel();
      _isFullscreenShowing = false;
      try {
        await ad.destroy();
      } catch (_) {}
    }
  }

  /// Загружает и показывает Rewarded Video строго по запросу пользователя.
  Future<RewardedAdStatus> showRewardedAd({
    String placement = 'daily_quota_reset',
  }) async {
    if (!isSupportedPlatform) {
      return RewardedAdStatus.unsupportedPlatform;
    }
    if (!_isInitialized) {
      await initialize();
    }
    if (!_isInitialized || _rewardedLoader == null) {
      return RewardedAdStatus.notAvailable;
    }
    if (!_isValidUnitId(_rewardedUnitId)) {
      return RewardedAdStatus.notAvailable;
    }
    if (_isFullscreenShowing) {
      return RewardedAdStatus.notAvailable;
    }

    _isFullscreenShowing = true;
    RewardedAd? ad;
    final completer = Completer<RewardedAdStatus>();
    bool earnedReward = false;
    Timer? safetyTimer;

    void finish(RewardedAdStatus status) {
      safetyTimer?.cancel();
      if (!completer.isCompleted) {
        completer.complete(status);
      }
    }

    try {
      ad = await _rewardedLoader!
          .loadAd(adRequest: AdRequest(adUnitId: _rewardedUnitId))
          .timeout(const Duration(seconds: 15));

      await ad.setAdEventListener(
        eventListener: RewardedAdEventListener(
          onAdShown: () {
            AnalyticsService.instance.trackAdShown(
              adType: 'rewarded',
              placement: placement,
            );
          },
          onAdImpression: (impressionData) {
            final raw = impressionData.getRawData();
            if (raw != null && raw.isNotEmpty) {
              unawaited(
                AnalyticsService.instance.reportYandexAdImpression(
                  rawImpressionJson: raw,
                  adType: AppMetricaAdType.rewarded,
                  adUnitId: _rewardedUnitId,
                  placementName: placement,
                ),
              );
            }
          },
          onRewarded: (reward) {
            earnedReward = true;
            policy.markRewardedShown();
          },
          onAdDismissed: () {
            finish(
              earnedReward
                  ? RewardedAdStatus.rewarded
                  : RewardedAdStatus.dismissedWithoutReward,
            );
          },
          onAdFailedToShow: (error) {
            debugPrint(
                '[PixelkaAdManager] Rewarded show failed: ${error.description}');
            AnalyticsService.instance.trackAdFailed(
              adType: 'rewarded',
              placement: placement,
              reason: error.description,
            );
            finish(RewardedAdStatus.notAvailable);
          },
        ),
      );

      safetyTimer = Timer(const Duration(seconds: 90), () {
        debugPrint('[PixelkaAdManager] Rewarded safety timeout');
        finish(
          earnedReward
              ? RewardedAdStatus.rewarded
              : RewardedAdStatus.notAvailable,
        );
      });

      await ad.show();
      return await completer.future;
    } catch (e) {
      debugPrint('[PixelkaAdManager] Rewarded load/show error: $e');
      AnalyticsService.instance.trackAdFailed(
        adType: 'rewarded',
        placement: placement,
        reason: e.toString(),
      );
      finish(RewardedAdStatus.notAvailable);
      return RewardedAdStatus.notAvailable;
    } finally {
      safetyTimer?.cancel();
      _isFullscreenShowing = false;
      try {
        await ad?.destroy();
      } catch (_) {}
    }
  }
}
