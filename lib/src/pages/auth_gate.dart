import 'package:ai_chat/src/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:ai_chat/src/data/services/ads/ad_service.dart';
import 'dart:math';

import '../data/services/auth_service.dart';
import '../data/services/subscription_service.dart';
import 'chat_page.dart';
import 'connect_telegram_page.dart';
import 'consent_page.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _shouldShowConnectPage = true;

  AppOpenAdLoader? _appOpenAdLoader;
  AppOpenAd? _appOpenAd;
  bool _isAdLoading = false;
  bool _isAdLoaded = false;
  bool _isAdShown = false;
  final _random = Random();
  bool _didTryToLoadAd = false;

  @override
  void initState() {
    super.initState();
    _checkIfSkippedTelegram();
  }

  Future<void> _loadAppOpenAd(SubscriptionService subService) async {
    if (kIsWeb) return;

    if (subService.subscriptionData?.subscriptionLevel != 'Free') {
      debugPrint("[AppOpenAd] Not a Free user, skipping ad.");
      return;
    }

    if (_random.nextInt(100) >= 50) {
      debugPrint("[AppOpenAd] 50% chance not met, skipping ad.");
      return;
    }

    debugPrint("[AppOpenAd] Chance met. Creating loader...");
    if (mounted) {
      setState(() {
        _isAdLoading = true;
      });
    }

    final adUnitId = AppConfig.appOpenAdId;

    _appOpenAdLoader = await AppOpenAdLoader.create(
      onAdLoaded: (AppOpenAd ad) {
        debugPrint("[AppOpenAd] Ad loaded successfully.");
        if (mounted) {
          setState(() {
            _appOpenAd = ad;
            _isAdLoaded = true;
            _isAdLoading = false;
          });
        }
      },
      onAdFailedToLoad: (dynamic error) {
        debugPrint("[AppOpenAd] Failed to load ad: ${error.description}");
        if (mounted) {
          setState(() {
            _isAdLoading = false;
          });
        }
        _appOpenAdLoader?.destroy();
        _appOpenAdLoader = null;
      },
    );

    try {
      final adRequestConfiguration = AdRequestConfiguration(adUnitId: adUnitId);
      _appOpenAdLoader!.loadAd(adRequestConfiguration: adRequestConfiguration);
    } catch (e) {
      debugPrint("[AppOpenAd] Error starting loadAd: $e");
      if (mounted) {
        setState(() {
          _isAdLoading = false;
        });
      }
    }
  }

  void _checkIfSkippedTelegram() async {
    const storage = FlutterSecureStorage();
    final skipped = await storage.read(key: 'skipped_telegram_connect');
    if (skipped == 'true') {
      if (mounted) {
        setState(() {
          _shouldShowConnectPage = false;
        });
      }
    }
  }

  void _markTelegramConnectSkippedOrDone() async {
    const storage = FlutterSecureStorage();
    final skipped = await storage.read(key: 'skipped_telegram_connect');
    if (skipped != 'true') {
      await storage.write(key: 'skipped_telegram_connect', value: 'true');
    }
    if (!mounted) return;
    if (!_shouldShowConnectPage) return;
    setState(() {
      _shouldShowConnectPage = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<AuthService, SubscriptionService>(
      builder: (context, authService, subService, child) {
        if (authService.isLoading || subService.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (!_didTryToLoadAd) {
          _didTryToLoadAd = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _loadAppOpenAd(subService);
            }
          });
        }

        if (_isAdLoaded && !_isAdShown) {
          _isAdShown = true;
          debugPrint("[AppOpenAd] Auth ready. Ad loaded. Showing ad...");

          _appOpenAd!.show();

          _appOpenAd!.setAdEventListener(
              eventListener: AppOpenAdEventListener(
            onAdDismissed: () {
              debugPrint("[AppOpenAd] Ad dismissed.");
              _appOpenAd!.destroy();
              _appOpenAd = null;
              if (mounted) setState(() {});
            },
            onAdFailedToShow: (dynamic error) {
              debugPrint("[AppOpenAd] Ad failed to show: ${error.description}");
              _appOpenAd!.destroy();
              _appOpenAd = null;
              if (mounted) setState(() {});
            },
          ));

          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (_isAdLoading) {
          debugPrint("[AppOpenAd] Auth ready, but ad is still loading...");
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (!authService.hasAcceptedTerms) {
          return const ConsentPage();
        }

        if (authService.connectionCode != null && _shouldShowConnectPage) {
          return ConnectTelegramPage(
            connectionCode: authService.connectionCode!,
            onConnected: _markTelegramConnectSkippedOrDone,
            onSkipped: _markTelegramConnectSkippedOrDone,
          );
        }

        return const ChatPage();
      },
    );
  }
}
