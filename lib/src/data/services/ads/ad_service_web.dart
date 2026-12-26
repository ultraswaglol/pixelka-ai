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

class AdRequestConfiguration {
  final String adUnitId;
  const AdRequestConfiguration({required this.adUnitId});
}

class AdRequestError {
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
}

class MobileAds {
  static Future<void> initialize() async {
    debugPrint("🌐 [Web] Yandex Ads (JS Interop): Initialized.");
  }
}

class RewardedAdLoader {
  static Future<RewardedAdLoader> create({
    required Function(RewardedAd) onAdLoaded,
    required Function(AdRequestError) onAdFailedToLoad,
  }) async {
    return RewardedAdLoader(onAdLoaded, onAdFailedToLoad);
  }

  final Function(RewardedAd) onAdLoaded;
  final Function(AdRequestError) onAdFailedToLoad;

  RewardedAdLoader(this.onAdLoaded, this.onAdFailedToLoad);

  void loadAd({required AdRequestConfiguration adRequestConfiguration}) {
    debugPrint(
        "🌐 [Web] Loading Rewarded Ad ID: ${adRequestConfiguration.adUnitId}");
    final ad = RewardedAd(adUnitId: adRequestConfiguration.adUnitId);
    onAdLoaded(ad);
  }

  void cancelLoading() {}
}

class RewardedAd {
  final String adUnitId;
  RewardedAdEventListener? _eventListener;

  RewardedAd({required this.adUnitId});

  void setAdEventListener({required RewardedAdEventListener eventListener}) {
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
  final Function()? onAdDismissed;
  final Function(dynamic)? onAdFailedToShow;
  final Function(Reward)? onRewarded;

  const RewardedAdEventListener({
    this.onAdDismissed,
    this.onAdFailedToShow,
    this.onRewarded,
  });
}

class InterstitialAdLoader {
  static Future<InterstitialAdLoader> create({
    required Function(InterstitialAd) onAdLoaded,
    required Function(AdRequestError) onAdFailedToLoad,
  }) async {
    return InterstitialAdLoader(onAdLoaded, onAdFailedToLoad);
  }

  final Function(InterstitialAd) onAdLoaded;
  final Function(AdRequestError) onAdFailedToLoad;

  InterstitialAdLoader(this.onAdLoaded, this.onAdFailedToLoad);

  void loadAd({required AdRequestConfiguration adRequestConfiguration}) {
    debugPrint(
        "🌐 [Web] Loading Interstitial Ad ID: ${adRequestConfiguration.adUnitId}");
    final ad = InterstitialAd(adUnitId: adRequestConfiguration.adUnitId);
    onAdLoaded(ad);
  }

  void cancelLoading() {}
}

class InterstitialAd {
  final String adUnitId;
  InterstitialAdEventListener? _eventListener;

  InterstitialAd({required this.adUnitId});

  void setAdEventListener(
      {required InterstitialAdEventListener eventListener}) {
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
  final Function()? onAdDismissed;
  final Function(dynamic)? onAdFailedToShow;
  const InterstitialAdEventListener(
      {this.onAdDismissed, this.onAdFailedToShow});
}

class AppOpenAdLoader {
  static Future<AppOpenAdLoader> create({
    required Function(AppOpenAd) onAdLoaded,
    required Function(AdRequestError) onAdFailedToLoad,
  }) async {
    return AppOpenAdLoader(onAdLoaded, onAdFailedToLoad);
  }

  final Function(AppOpenAd) onAdLoaded;
  final Function(AdRequestError) onAdFailedToLoad;

  AppOpenAdLoader(this.onAdLoaded, this.onAdFailedToLoad);

  void loadAd({required AdRequestConfiguration adRequestConfiguration}) {
    debugPrint(
        "🌐 [Web] Loading AppOpenAd (Fullscreen) ID: ${adRequestConfiguration.adUnitId}");
    final ad = AppOpenAd(adUnitId: adRequestConfiguration.adUnitId);
    onAdLoaded(ad);
  }

  void destroy() {}
}

class AppOpenAd {
  final String adUnitId;
  AppOpenAdEventListener? _eventListener;

  AppOpenAd({required this.adUnitId});

  void setAdEventListener({required AppOpenAdEventListener eventListener}) {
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

class AdRequest {
  const AdRequest();
}
