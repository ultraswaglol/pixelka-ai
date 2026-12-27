import 'dart:async';
import 'dart:js_interop';
import 'package:material_ui/material_ui.dart';

@JS('pixelkaAds')
external JSPixelkaAds get pixelkaAds;

@JS()
@staticInterop
class JSPixelkaAds {}

extension JSPixelkaAdsExtension on JSPixelkaAds {
  external void showFullscreenAd(JSAdConfig config);
}

@JS()
@staticInterop
@anonymous
class JSAdConfig {
  external factory JSAdConfig({
    required String blockId,
    required String type,
    JSFunction? onOpen,
    JSFunction? onClose,
    JSFunction? onError,
    JSFunction? onRewarded,
  });
}

class AdRequest {
  final String adUnitId;
  const AdRequest({required this.adUnitId});
}

class AdRequestError implements Exception {
  final int code;
  final String description;
  const AdRequestError({this.code = 0, this.description = "Web Error"});
}

class Reward {
  final int amount;
  final String type;
  const Reward({this.amount = 1, this.type = "web_reward"});
}

class ImpressionData {
  final String? data;
  const ImpressionData({this.data});
  String? getRawData() => data;
}

class YandexAds {
  static Future<void> initialize() async {
    debugPrint("🌐 [Web] Yandex Ads (JS Interop): Initialized.");
  }

  static Future<void> setUserConsent(bool consent) async {}
}

class RewardedAdLoader {
  Future<RewardedAd> loadAd({required AdRequest adRequest}) async {
    debugPrint("🌐 [Web] Loading Rewarded Ad ID: ${adRequest.adUnitId}");
    return RewardedAd(adUnitId: adRequest.adUnitId);
  }

  void cancelLoading() {}
  void destroy() {}
}

class RewardedAd {
  final String adUnitId;
  RewardedAdEventListener? _eventListener;

  RewardedAd({required this.adUnitId});

  Future<void> setAdEventListener(
      {required RewardedAdEventListener eventListener}) async {
    _eventListener = eventListener;
  }

  Future<void> show() async {
    debugPrint("🌐 [Web] Showing Rewarded Ad via JS Interop...");

    try {
      pixelkaAds.showFullscreenAd(JSAdConfig(
        blockId: adUnitId,
        type: 'rewarded',
        onOpen: (() {
          debugPrint("🌐 [Web] Ad Open Callback");
        }).toJS,
        onClose: (() {
          _eventListener?.onAdDismissed?.call();
        }).toJS,
        onError: ((JSString errorMsg) {
          final msg = errorMsg.toDart;
          debugPrint("🌐 [Web] Ad Error Callback: $msg");
          _eventListener?.onAdFailedToShow
              ?.call(AdRequestError(description: msg));
        }).toJS,
        onRewarded: (() {
          debugPrint("🌐 [Web] Rewarded Callback");
          _eventListener?.onRewarded
              ?.call(const Reward(amount: 1, type: "web"));
        }).toJS,
      ));
    } catch (e) {
      debugPrint("🔴 [Web] JS Interop Error: $e");
      _eventListener?.onAdFailedToShow
          ?.call(const AdRequestError(description: "JS Interop Failed"));
    }
  }

  Future<void> destroy() async {}
}

class RewardedAdEventListener {
  final Function()? onAdShown;
  final Function()? onAdDismissed;
  final Function(dynamic)? onAdFailedToShow;
  final Function(Reward)? onRewarded;
  final Function(ImpressionData)? onAdImpression;

  const RewardedAdEventListener({
    this.onAdShown,
    this.onAdDismissed,
    this.onAdFailedToShow,
    this.onRewarded,
    this.onAdImpression,
  });
}

class InterstitialAdLoader {
  Future<InterstitialAd> loadAd({required AdRequest adRequest}) async {
    debugPrint("🌐 [Web] Loading Interstitial Ad ID: ${adRequest.adUnitId}");
    return InterstitialAd(adUnitId: adRequest.adUnitId);
  }

  void cancelLoading() {}
  void destroy() {}
}

class InterstitialAd {
  final String adUnitId;
  InterstitialAdEventListener? _eventListener;

  InterstitialAd({required this.adUnitId});

  Future<void> setAdEventListener(
      {required InterstitialAdEventListener eventListener}) async {
    _eventListener = eventListener;
  }

  Future<void> show() async {
    debugPrint("🌐 [Web] Showing Interstitial Ad via JS Interop...");

    try {
      pixelkaAds.showFullscreenAd(JSAdConfig(
        blockId: adUnitId,
        type: 'fullscreen',
        onOpen: (() {}).toJS,
        onClose: (() {
          _eventListener?.onAdDismissed?.call();
        }).toJS,
        onError: ((JSString errorMsg) {
          final msg = errorMsg.toDart;
          debugPrint("🌐 [Web] Ad Error: $msg");
          _eventListener?.onAdFailedToShow
              ?.call(AdRequestError(description: msg));
        }).toJS,
        onRewarded: null,
      ));
    } catch (e) {
      debugPrint("🔴 [Web] JS Interop Error: $e");
    }
  }

  Future<void> destroy() async {}
}

class InterstitialAdEventListener {
  final Function()? onAdShown;
  final Function()? onAdDismissed;
  final Function(dynamic)? onAdFailedToShow;
  final Function(ImpressionData)? onAdImpression;
  const InterstitialAdEventListener({
    this.onAdShown,
    this.onAdDismissed,
    this.onAdFailedToShow,
    this.onAdImpression,
  });
}

class AppOpenAdLoader {
  Future<AppOpenAd> loadAd({required AdRequest adRequest}) async {
    debugPrint(
        "🌐 [Web] Loading AppOpenAd (Fullscreen) ID: ${adRequest.adUnitId}");
    return AppOpenAd(adUnitId: adRequest.adUnitId);
  }

  void cancelLoading() {}
  void destroy() {}
}

class AppOpenAd {
  final String adUnitId;
  AppOpenAdEventListener? _eventListener;

  AppOpenAd({required this.adUnitId});

  Future<void> setAdEventListener(
      {required AppOpenAdEventListener eventListener}) async {
    _eventListener = eventListener;
  }

  Future<void> show() async {
    debugPrint("🌐 [Web] Showing AppOpenAd via JS Interop...");
    try {
      pixelkaAds.showFullscreenAd(JSAdConfig(
        blockId: adUnitId,
        type: 'fullscreen',
        onOpen: (() {}).toJS,
        onClose: (() {
          _eventListener?.onAdDismissed?.call();
        }).toJS,
        onError: ((JSString errorMsg) {
          _eventListener?.onAdFailedToShow
              ?.call(AdRequestError(description: errorMsg.toDart));
        }).toJS,
        onRewarded: null,
      ));
    } catch (e) {
      debugPrint("🔴 [Web] JS Interop Error: $e");
    }
  }

  Future<void> destroy() async {}
}

class AppOpenAdEventListener {
  final Function()? onAdDismissed;
  final Function(dynamic)? onAdFailedToShow;
  const AppOpenAdEventListener({this.onAdDismissed, this.onAdFailedToShow});
}

class BannerAd {
  final String adUnitId;
  BannerAd({
    required this.adUnitId,
    required dynamic adSize,
    required dynamic adRequest,
    required dynamic onAdLoaded,
    required dynamic onAdFailedToLoad,
  });
  Future<void> loadAd() async {}
  Future<void> destroy() async {}
}

class AdWidget extends StatelessWidget {
  final BannerAd bannerAd;
  const AdWidget({super.key, required this.bannerAd});
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class BannerAdSize {
  static const inline = _BannerAdSizeInline();
}

class _BannerAdSizeInline {
  const _BannerAdSizeInline();
  dynamic call({required int width, required int maxHeight}) {}
}
