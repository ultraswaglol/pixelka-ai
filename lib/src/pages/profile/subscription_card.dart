import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/data/services/payment_service.dart';
import 'package:ai_chat/src/data/services/subscription_service.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:ai_chat/src/data/services/ads/ad_service.dart';
import 'package:ai_chat/src/pages/payment_page.dart';

class SubscriptionCard extends StatelessWidget {
  const SubscriptionCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Consumer<SubscriptionService>(
      builder: (context, subscription, child) {
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18.0),
            gradient: LinearGradient(
              colors: [
                theme.colorScheme.primary.withAlpha(77),
                theme.colorScheme.secondary.withAlpha(77),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(26),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(2.0),
            child: Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16.0),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _CardHeader(
                      icon: Icons.star_outline_rounded,
                      title: l10n.yourSubscription,
                    ),
                    const SizedBox(height: 16),
                    _buildContent(context, subscription),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildContent(BuildContext context, SubscriptionService subscription) {
    final l10n = AppLocalizations.of(context)!;
    final data = subscription.subscriptionData;

    if (subscription.isLoading && data == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (subscription.error != null) {
      return Center(
          child: Text(subscription.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)));
    }

    if (data != null) {
      return _SubscriptionDataView(data: data);
    }

    return Center(child: Text(l10n.errorLoadingData));
  }
}

class _SubscriptionDataView extends StatefulWidget {
  final SubscriptionData data;
  const _SubscriptionDataView({required this.data});

  @override
  State<_SubscriptionDataView> createState() => _SubscriptionDataViewState();
}

class _SubscriptionDataViewState extends State<_SubscriptionDataView> {
  bool _isLoadingAd = false;
  RewardedAdLoader? _rewardedAdLoader;

  @override
  void initState() {
    super.initState();
    _createRewardedAdLoader();
  }

  @override
  void dispose() {
    _rewardedAdLoader?.cancelLoading();
    super.dispose();
  }

  Future<void> _createRewardedAdLoader() async {
    _rewardedAdLoader = await RewardedAdLoader.create(
      onAdLoaded: (RewardedAd ad) {
        debugPrint("--- [SDK] SUCCESS: Ad Loaded! Now showing... ---");
        if (mounted) {
          setState(() {
            _isLoadingAd = false;
          });
        }
        ad.show();
        ad.setAdEventListener(
          eventListener: RewardedAdEventListener(
            onAdDismissed: () => debugPrint("--- [SDK] Ad Dismissed ---"),
            onRewarded: (reward) async {
              debugPrint("--- [SDK] REWARDED! Applying server logic...");

              if (!mounted) return;
              final subscriptionService = context.read<SubscriptionService>();

              final success = await subscriptionService.applyAdReward();

              if (!mounted) return;
              final scaffoldMessenger = ScaffoldMessenger.of(context);
              final l10n = AppLocalizations.of(context)!;

              scaffoldMessenger
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                  content:
                      Text(success ? l10n.rewardReceived : l10n.rewardError),
                  behavior: SnackBarBehavior.floating,
                ));
            },
            onAdFailedToShow: (error) => debugPrint(
                "--- [SDK] ERROR: Failed to show ad. Desc: ${error.description} ---"),
          ),
        );
      },
      onAdFailedToLoad: (AdRequestError error) {
        debugPrint(
            "--- [SDK] ERROR: Failed to load ad. Code: ${error.code}, Desc: ${error.description} ---");
        if (mounted) {
          setState(() {
            _isLoadingAd = false;
          });
        }
      },
    );
  }

  Future<void> _loadAndShowAd() async {
    if (_rewardedAdLoader == null) {
      debugPrint("--- [ERROR] Loader is not ready yet! ---");
      await _createRewardedAdLoader();
    }
    if (mounted) {
      setState(() {
        _isLoadingAd = true;
      });
    }
    debugPrint("--- [Button] Using existing loader to load an ad... ---");

    final adUnitId = AppConfig.rewardedAdUnitId;

    if (adUnitId.isEmpty || adUnitId == 'URL_NOT_FOUND') {
      debugPrint("⚠️ Rewarded Ad Unit ID missing in config.");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Ошибка конфигурации рекламы."),
          backgroundColor: Colors.red,
        ));
        setState(() {
          _isLoadingAd = false;
        });
      }
      return;
    }

    final adRequestConfiguration = AdRequestConfiguration(adUnitId: adUnitId);
    _rewardedAdLoader!.loadAd(adRequestConfiguration: adRequestConfiguration);
  }

  Future<void> _initiatePayment(BuildContext context,
      {bool isReset = false}) async {
    if (!mounted) return;

    final paymentService = context.read<PaymentService>();
    final subscriptionService = context.read<SubscriptionService>();
    final l10n = AppLocalizations.of(context)!;
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final theme = Theme.of(context);

    scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Text(l10n.paymentProcessing),
        duration: const Duration(seconds: 10),
      ),
    );

    final url = isReset
        ? await paymentService.createResetLimitLink()
        : await paymentService.createPaymentLink();

    if (!mounted) return;
    scaffoldMessenger.hideCurrentSnackBar();

    if (url != null) {
      final result = await navigator.push<bool>(
        MaterialPageRoute(
          builder: (context) => PaymentPage(
            url: url,
            title: isReset ? l10n.resetLimitPageTitle : l10n.paymentPageTitle,
          ),
        ),
      );

      if (!mounted) return;

      if (result == true) {
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content:
                Text(isReset ? l10n.paymentSuccessReset : l10n.paymentSuccess),
            backgroundColor: Colors.green,
          ),
        );
        subscriptionService.fetchSubscriptionData();
      } else if (result == false) {
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: Text(l10n.paymentFailed),
            backgroundColor: theme.colorScheme.error,
          ),
        );
      }
    } else {
      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: Text(paymentService.error ??
              (isReset ? l10n.errorPaymentLinkReset : l10n.errorPaymentLink)),
          backgroundColor: theme.colorScheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final paymentService = context.watch<PaymentService>();
    final subscriptionService = context.watch<SubscriptionService>();
    final isBasic = widget.data.subscriptionLevel == 'Basic';
    final isFree = widget.data.subscriptionLevel == 'Free';
    final isButtonDisabled =
        _isLoadingAd || subscriptionService.isApplyingReward;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InfoRow(title: l10n.plan, value: widget.data.subscriptionLevel),
        const SizedBox(height: 8),
        if (isFree)
          _InfoRow(
              title: l10n.requestsUsed,
              value:
                  '${widget.data.requestsUsed} / ${widget.data.requestsLimit}'),
        if (widget.data.imageLimit > 0)
          _InfoRow(
              title: l10n.imageGenerations,
              value:
                  '${widget.data.generatedImages} / ${widget.data.imageLimit}'),
        const SizedBox(height: 8),
        if (widget.data.endDate != null)
          _InfoRow(
              title: l10n.activeUntil,
              value: DateFormat('dd.MM.yyyy').format(widget.data.endDate!)),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          icon: const Icon(Icons.add_shopping_cart_rounded),
          label: Text(isBasic ? l10n.manageSubscription : l10n.buySubscription),
          onPressed:
              paymentService.isLoading ? null : () => _initiatePayment(context),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.0),
            ),
          ),
        ),
        if (isBasic) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(l10n.buyLimitReset),
            onPressed: paymentService.isLoading
                ? null
                : () => _initiatePayment(context, isReset: true),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: isButtonDisabled
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.ondemand_video_outlined, size: 18),
            label: Text(l10n.watchAd),
            onPressed: isButtonDisabled ? null : _loadAndShowAd,
          ),
        ],
        if (isFree) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: isButtonDisabled
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.ondemand_video_outlined, size: 18),
            label: Text(l10n.watchAdFree),
            onPressed: isButtonDisabled ? null : _loadAndShowAd,
          ),
        ]
      ],
    );
  }
}

class _CardHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const _CardHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: Colors.amber, size: 28),
        const SizedBox(width: 12),
        Text(title, style: theme.textTheme.titleLarge),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String title;
  final String value;
  const _InfoRow({required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title,
            style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant, fontSize: 16)),
        Text(value,
            style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.bold)),
      ],
    );
  }
}
