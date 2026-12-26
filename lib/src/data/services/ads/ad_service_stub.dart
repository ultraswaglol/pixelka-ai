import 'dart:async';
import 'package:material_ui/material_ui.dart';

class MobileAds {
  static Future<void> initialize() async {
    debugPrint("WEB STUB: MobileAds.initialize() called. Skipping.");
  }
}

class RewardedAdLoader {
  static Future<RewardedAdLoader> create({
    required Function(RewardedAd) onAdLoaded,
    required Function(AdRequestError) onAdFailedToLoad,
  }) async {
    debugPrint("WEB STUB: RewardedAdLoader.create() called.");
    return RewardedAdLoader();
  }

  void loadAd({required AdRequestConfiguration adRequestConfiguration}) {
    debugPrint(
        "WEB STUB: RewardedAdLoader.loadAd() called. Triggering failure.");
  }

  void cancelLoading() {}
}

class RewardedAd {
  Future<void> show() async {}
  void setAdEventListener({required RewardedAdEventListener eventListener}) {}
  Future<void> destroy() async {}
}

class AdRequestConfiguration {
  final String adUnitId;
  const AdRequestConfiguration({required this.adUnitId});
}

class RewardedAdEventListener {
  final Function()? onAdDismissed;
  final Function(dynamic)? onAdFailedToShow;
  final Function(dynamic)? onRewarded;
  const RewardedAdEventListener(
      {this.onAdDismissed, this.onAdFailedToShow, this.onRewarded});
}

class AdRequestError {
  final int code;
  final String description;
  const AdRequestError({this.code = 0, this.description = "Web Stub Error"});
}

class ImpressionData {
  final String? data;
  const ImpressionData({this.data});
}

class Reward {
  final int amount;
  final String type;
  const Reward({this.amount = 0, this.type = "web"});
}

class AppOpenAdLoader {
  static Future<AppOpenAdLoader> create({
    required Function(AppOpenAd) onAdLoaded,
    required Function(AdRequestError) onAdFailedToLoad,
  }) async {
    debugPrint("WEB STUB: AppOpenAdLoader.create() called.");
    onAdFailedToLoad(
        const AdRequestError(description: "AppOpenAd not supported on Web"));
    return AppOpenAdLoader();
  }

  void loadAd({required AdRequestConfiguration adRequestConfiguration}) {
    debugPrint("WEB STUB: AppOpenAdLoader.loadAd() called.");
  }

  void destroy() {}
}

class AppOpenAd {
  Future<void> show() async {}
  void setAdEventListener({required AppOpenAdEventListener eventListener}) {}
  Future<void> destroy() async {}
}

class AppOpenAdEventListener {
  final Function()? onAdDismissed;
  final Function(dynamic)? onAdFailedToShow;
  const AppOpenAdEventListener({this.onAdDismissed, this.onAdFailedToShow});
}

class InterstitialAdLoader {
  static Future<InterstitialAdLoader> create({
    required Function(InterstitialAd) onAdLoaded,
    required Function(AdRequestError) onAdFailedToLoad,
  }) async {
    debugPrint("WEB STUB: InterstitialAdLoader.create() called.");
    onAdFailedToLoad(const AdRequestError(
        description: "InterstitialAd not supported on Web"));
    return InterstitialAdLoader();
  }

  void loadAd({required AdRequestConfiguration adRequestConfiguration}) {
    debugPrint("WEB STUB: InterstitialAdLoader.loadAd() called.");
  }

  void cancelLoading() {}
}

class InterstitialAd {
  Future<void> show() async {}
  void setAdEventListener(
      {required InterstitialAdEventListener eventListener}) {}
  Future<void> destroy() async {}
}

class InterstitialAdEventListener {
  final Function()? onAdDismissed;
  final Function(dynamic)? onAdFailedToShow;
  const InterstitialAdEventListener(
      {this.onAdDismissed, this.onAdFailedToShow});
}

class BannerAd {
  final String adUnitId;
  final BannerAdSize adSize;
  final AdRequest adRequest;
  final Function() onAdLoaded;
  final Function(AdRequestError) onAdFailedToLoad;
  final Function()? onAdClicked;
  final Function(ImpressionData?)? onImpression;

  BannerAd({
    required this.adUnitId,
    required this.adSize,
    required this.adRequest,
    required this.onAdLoaded,
    required this.onAdFailedToLoad,
    this.onAdClicked,
    this.onImpression,
  });

  Future<void> loadAd() async {
    debugPrint("WEB STUB: BannerAd.loadAd() called. Triggering failure.");
    onAdFailedToLoad(
        const AdRequestError(description: "BannerAd not supported on Web"));
  }

  Future<void> destroy() async {}
}

class BannerAdSize {
  final int width;
  final int height;
  const BannerAdSize.inline({required this.width, required int maxHeight})
      : height = maxHeight;

  double toDouble() => height.toDouble();
}

class AdRequest {
  const AdRequest();
}

class AdWidget extends StatelessWidget {
  final BannerAd bannerAd;
  const AdWidget({super.key, required this.bannerAd});

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
