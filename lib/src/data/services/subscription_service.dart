import 'dart:async';
import 'dart:convert';
import 'package:ai_chat/src/config/app_config.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'auth_service.dart';

import 'package:ai_chat/src/data/services/ads/ad_service.dart';
import 'package:ai_chat/l10n/app_localizations.dart';

class SubscriptionData {
  final String subscriptionLevel;
  final int requestsUsed;
  final int requestsLimit;
  final int generatedImages;
  final int imageLimit;
  final DateTime? endDate;
  final DateTime? requestsMonthStart;

  SubscriptionData({
    required this.subscriptionLevel,
    required this.requestsUsed,
    required this.requestsLimit,
    required this.generatedImages,
    required this.imageLimit,
    this.endDate,
    this.requestsMonthStart,
  });

  factory SubscriptionData.fromJson(Map<String, dynamic> json) {
    int reqLimit = 10;
    int imgLimit = 0;
    if (json['subscription_level'] == 'Basic') {
      reqLimit = 1000;
      imgLimit = 10;
    }

    int parsedRequestsUsed = 0;
    final requestsUsedValue = json['requests_used'];
    if (requestsUsedValue is int) {
      parsedRequestsUsed = requestsUsedValue;
    } else if (requestsUsedValue is String) {
      parsedRequestsUsed = int.tryParse(requestsUsedValue) ?? 0;
    }

    int parsedGeneratedImages = 0;
    final generatedImagesValue = json['generated_image'];
    if (generatedImagesValue is int) {
      parsedGeneratedImages = generatedImagesValue;
    } else if (generatedImagesValue is String) {
      parsedGeneratedImages = int.tryParse(generatedImagesValue) ?? 0;
    }

    DateTime? parsedMonthStart;
    if (json['requests_month_start'] != null) {
      try {
        parsedMonthStart = DateTime.parse(json['requests_month_start']);
      } catch (e) {
        debugPrint(
            "Error parsing requests_month_start: ${json['requests_month_start']} - $e");
        parsedMonthStart = null;
      }
    }

    return SubscriptionData(
      subscriptionLevel: json['subscription_level'] ?? 'Free',
      requestsUsed: parsedRequestsUsed,
      requestsLimit: reqLimit,
      generatedImages: parsedGeneratedImages,
      imageLimit: imgLimit,
      endDate:
          json['end_date'] != null ? DateTime.tryParse(json['end_date']) : null,
      requestsMonthStart: parsedMonthStart,
    );
  }
}

class SubscriptionService extends ChangeNotifier {
  AuthService _authService;
  SubscriptionData? _subscriptionData;
  bool _isLoading = true;
  String? _error;
  bool _isFetching = false;
  bool _isUpdating = false;
  bool _isApplyingReward = false;

  int _localRequestsRemaining = 0;

  SubscriptionData? get subscriptionData => _subscriptionData;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isApplyingReward => _isApplyingReward;

  int get localRequestsRemaining => _localRequestsRemaining;

  late final String _subscriptionUrl;
  late final String _apiToken;
  late final String _updateCounterUrl;
  late final String _adRewardUrl;

  SubscriptionService(this._authService) {
    _subscriptionUrl = AppConfig.subscriptionUrl;
    _apiToken = AppConfig.apiToken;
    _updateCounterUrl = AppConfig.updateCounterUrl;
    _adRewardUrl = AppConfig.adRewardUrl;

    _authService.addListener(_onAuthServiceChanged);
    _onAuthServiceChanged();
  }

  void updateDependencies(AuthService newAuthService) {
    _authService.removeListener(_onAuthServiceChanged);
    _authService = newAuthService;
    _authService.addListener(_onAuthServiceChanged);
    _subscriptionData = null;
    _localRequestsRemaining = 0;
    _onAuthServiceChanged();
  }

  void _onAuthServiceChanged() {
    if (_authService.userId != null && _subscriptionData == null) {
      fetchSubscriptionData();
    } else if (_authService.userId == null) {
      _subscriptionData = null;
      _localRequestsRemaining = 0;
      _isLoading = true;
      _isFetching = false;
      _isUpdating = false;
      _error = null;
      notifyListeners();
    }
  }

  Map<String, String> get _headers {
    return {
      'Content-Type': 'application/json',
      if (_apiToken.isNotEmpty) 'Authorization': _apiToken,
      'User-Agent': 'PixelkaApp/1.0 (Android; Mobile)',
      'Accept': 'application/json',
    };
  }

  Future<void> fetchSubscriptionData() async {
    if (_isFetching) return;

    final currentUserId = _authService.userId;

    if (currentUserId == null || _subscriptionUrl == 'URL_NOT_FOUND') {
      _error = currentUserId == null
          ? "Пользователь не авторизован."
          : "URL для подписки не найден";
      _isLoading = false;
      _subscriptionData = null;
      _localRequestsRemaining = 0;
      notifyListeners();
      return;
    }

    if (_subscriptionData == null) {
      _isLoading = true;
    }
    _error = null;
    _isFetching = true;
    notifyListeners();

    SubscriptionData? fetchedData;
    String? fetchError;
    const int maxRetries = 3;
    const Duration retryDelay = Duration(seconds: 2);

    try {
      for (int i = 0; i < maxRetries; i++) {
        try {
          final response = await http
              .post(
                Uri.parse(_subscriptionUrl),
                headers: _headers,
                body: json.encode({'userId': currentUserId}),
              )
              .timeout(const Duration(seconds: 15));

          if (response.statusCode == 200) {
            try {
              final responseData = json.decode(response.body);
              if (responseData is List && responseData.isNotEmpty) {
                if (responseData[0] is Map<String, dynamic>) {
                  fetchedData = SubscriptionData.fromJson(responseData[0]);
                } else {
                  fetchError = "Неверный формат данных от сервера.";
                }
              } else if (responseData is Map<String, dynamic>) {
                fetchedData = SubscriptionData.fromJson(responseData);
              } else {
                fetchError = "Неверный формат данных от сервера.";
              }

              if (fetchedData != null) {
                _subscriptionData = fetchedData;
                _resetLocalCountersIfNeeded();
                fetchError = null;
                break;
              }
            } catch (jsonError) {
              fetchError = "Ошибка обработки ответа сервера.";
            }
          } else {
            fetchError = "Ошибка сервера: ${response.statusCode}.";
          }
        } catch (e) {
          fetchError = "Ошибка сети.";
        }

        if (i < maxRetries - 1 && fetchError != null) {
          await Future.delayed(retryDelay);
        }
      }
    } finally {
      _isFetching = false;
      if (_isLoading) {
        _isLoading = false;
      }
    }

    if (fetchedData == null) {
      _subscriptionData = null;
      _error = fetchError;
      _localRequestsRemaining = 0;
    } else {
      _error = null;
    }

    if (ChangeNotifier.debugAssertNotDisposed(this)) {
      notifyListeners();
    }
  }

  Future<void> incrementRequestsUsed() async {
    if (_isUpdating) return;

    final currentUserId = _authService.userId;
    if (currentUserId == null || _updateCounterUrl == 'URL_NOT_FOUND') {
      return;
    }

    _isUpdating = true;
    try {
      await http
          .post(
            Uri.parse(_updateCounterUrl),
            headers: _headers,
            body: json.encode({'userId': currentUserId}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint("SubscriptionService: Network error incrementing counter: $e");
    } finally {
      _isUpdating = false;
    }
  }

  Future<bool> applyAdReward() async {
    final currentUserId = _authService.userId;
    if (currentUserId == null || _adRewardUrl == 'URL_NOT_FOUND') {
      _error = "UserID или URL для награды не найдены.";
      return false;
    }

    _isApplyingReward = true;
    _error = null;
    notifyListeners();

    try {
      final response = await http
          .post(
            Uri.parse(_adRewardUrl),
            headers: _headers,
            body: json.encode({
              'userId': currentUserId,
              'event': 'ad_rewarded',
              'timestamp': DateTime.now().toIso8601String(),
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        await fetchSubscriptionData();
        return true;
      } else {
        _error = "Ошибка сервера: ${response.statusCode}";
        return false;
      }
    } catch (e) {
      _error = "Сетевая ошибка.";
      return false;
    } finally {
      _isApplyingReward = false;
      if (ChangeNotifier.debugAssertNotDisposed(this)) {
        notifyListeners();
      }
    }
  }

  void _resetLocalCountersIfNeeded() {
    if (_subscriptionData == null) return;

    if (_subscriptionData!.subscriptionLevel == 'Free') {
      _localRequestsRemaining =
          _subscriptionData!.requestsLimit - _subscriptionData!.requestsUsed;
    } else if (_subscriptionData!.subscriptionLevel == 'Basic') {
      _localRequestsRemaining = _subscriptionData!.requestsLimit;
    } else {
      _localRequestsRemaining = 0;
    }
    if (_localRequestsRemaining < 0) _localRequestsRemaining = 0;
  }

  void decrementLocalRequests() {
    if (_localRequestsRemaining > 0) {
      _localRequestsRemaining--;
    }
  }

  Future<void> showLimitResetOffer(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;

    final bool? shouldWatch = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text(
          "Лимит исчерпан 😔",
          textAlign: TextAlign.center,
        ),
        content: const Text(
          "Ваши бесплатные запросы закончились. Посмотрите короткую рекламу, чтобы получить дополнительные запросы бесплатно!",
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text("Смотреть рекламу"),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (shouldWatch == true) {
      if (!context.mounted) return;
      _loadAndShowRewardedAd(context);
    }
  }

  Future<void> _loadAndShowRewardedAd(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final adUnitId = AppConfig.rewardedAdUnitId;

    if (adUnitId.isEmpty || adUnitId == 'URL_NOT_FOUND') {
      debugPrint("⚠️ Rewarded Ad Unit ID missing in config.");
      messenger.showSnackBar(const SnackBar(
        content: Text("Ошибка конфигурации рекламы."),
        backgroundColor: Colors.red,
      ));
      return;
    }

    messenger.showSnackBar(
      const SnackBar(
          content: Text("Загрузка рекламы..."), duration: Duration(seconds: 1)),
    );

    try {
      final adLoader = await RewardedAdLoader.create(
        onAdLoaded: (RewardedAd ad) {
          ad.show();
          ad.setAdEventListener(
            eventListener: RewardedAdEventListener(
              onAdDismissed: () {
                debugPrint("Ad dismissed");
              },
              onRewarded: (reward) async {
                debugPrint("💰 Reward received! Updating backend...");
                final success = await applyAdReward();

                if (messenger.mounted) {
                  messenger.showSnackBar(SnackBar(
                    content:
                        Text(success ? l10n.rewardReceived : l10n.rewardError),
                    backgroundColor: success ? Colors.green : Colors.red,
                  ));
                }
              },
              onAdFailedToShow: (error) {
                debugPrint("Ad failed to show: ${error.description}");
                if (messenger.mounted) {
                  messenger.showSnackBar(const SnackBar(
                    content: Text("Не удалось показать рекламу."),
                    backgroundColor: Colors.red,
                  ));
                }
              },
            ),
          );
        },
        onAdFailedToLoad: (AdRequestError error) {
          debugPrint("Failed to load ad: ${error.description}");
          if (messenger.mounted) {
            messenger.showSnackBar(SnackBar(
              content:
                  Text("Не удалось загрузить рекламу: ${error.description}"),
              backgroundColor: Colors.red,
            ));
          }
        },
      );

      adLoader.loadAd(
          adRequestConfiguration: AdRequestConfiguration(adUnitId: adUnitId));
    } catch (e) {
      debugPrint("Error creating ad loader: $e");
      if (messenger.mounted) {
        messenger.showSnackBar(const SnackBar(
          content: Text("Ошибка при создании рекламного лоадера."),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  @override
  void dispose() {
    _authService.removeListener(_onAuthServiceChanged);
    super.dispose();
  }
}
