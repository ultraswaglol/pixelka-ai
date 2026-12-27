import 'dart:async';
import 'package:material_ui/material_ui.dart';

class YandexAds {
  static Future<void> initialize() async {
    debugPrint("STUB: YandexAds.initialize() called. Skipping.");
  }

  static Future<void> setUserConsent(bool consent) async {}
}

class AdRequest {
  final String adUnitId;
  const AdRequest({required this.adUnitId});
}

class AdRequestError implements Exception {
  final int code;
  final String description;
  const AdRequestError({this.code = 0, this.description = "Stub Error"});
}

class ImpressionData {
  final String? data;
  const ImpressionData({this.data});
  String? getRawData() => data;
}

class Reward {
  final int amount;
  final String type;
  const Reward({this.amount = 0, this.type = "stub"});
}

class RewardedAdLoader {
  Future<RewardedAd> loadAd({required AdRequest adRequest}) async {
    throw const AdRequestError(description: "RewardedAd not supported here");
  }

  void cancelLoading() {}
  void destroy() {}
}

class RewardedAd {
  Future<void> show() async {}
  Future<void> setAdEventListener(
      {required RewardedAdEventListener eventListener}) async {}
  Future<void> destroy() async {}
}

class RewardedAdEventListener {
  final Function()? onAdShown;
  final Function()? onAdDismissed;
  final Function(dynamic)? onAdFailedToShow;
  final Function(dynamic)? onRewarded;
  final Function(ImpressionData)? onAdImpression;
  const RewardedAdEventListener({
    this.onAdShown,
    this.onAdDismissed,
    this.onAdFailedToShow,
    this.onRewarded,
    this.onAdImpression,
  });
}

class AppOpenAdLoader {
  Future<AppOpenAd> loadAd({required AdRequest adRequest}) async {
    throw const AdRequestError(description: "AppOpenAd not supported here");
  }

  void cancelLoading() {}
  void destroy() {}
}

class AppOpenAd {
  Future<void> show() async {}
  Future<void> setAdEventListener(
      {required AppOpenAdEventListener eventListener}) async {}
  Future<void> destroy() async {}
}

class AppOpenAdEventListener {
  final Function()? onAdDismissed;
  final Function(dynamic)? onAdFailedToShow;
  const AppOpenAdEventListener({this.onAdDismissed, this.onAdFailedToShow});
}

class InterstitialAdLoader {
  Future<InterstitialAd> loadAd({required AdRequest adRequest}) async {
    throw const AdRequestError(
        description: "InterstitialAd not supported here");
  }

  void cancelLoading() {}
  void destroy() {}
}

class InterstitialAd {
  Future<void> show() async {}
  Future<void> setAdEventListener(
      {required InterstitialAdEventListener eventListener}) async {}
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
    onAdFailedToLoad(
        const AdRequestError(description: "BannerAd not supported here"));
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

class AdWidget extends StatelessWidget {
  final BannerAd bannerAd;
  const AdWidget({super.key, required this.bannerAd});

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
