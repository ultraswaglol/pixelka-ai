import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/referral_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class ReferralCard extends StatelessWidget {
  const ReferralCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Consumer<ReferralService>(
      builder: (context, referral, child) {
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
                    CardHeader(
                      icon: Icons.group_add_outlined,
                      title: l10n.referralSystem,
                    ),
                    const SizedBox(height: 16),
                    _buildContent(context, referral),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildContent(BuildContext context, ReferralService referral) {
    final l10n = AppLocalizations.of(context)!;
    final data = referral.referralData;

    if (referral.isLoading && data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (referral.error != null) {
      return Center(
          child: Text(referral.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)));
    }
    if (data != null) {
      return Column(
        children: [
          _ReferralDataView(data: data),
          const SizedBox(height: 16),
          _ApplyCodeSection(),
        ],
      );
    }
    return Center(child: Text(l10n.errorLoadingData));
  }
}

class _ReferralDataView extends StatelessWidget {
  final ReferralData data;
  const _ReferralDataView({required this.data});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InfoRow(
              title: l10n.yourBalance,
              value: "${data.balance} ${l10n.currencyRub}"),
          const SizedBox(height: 16),
          Text(l10n.yourReferralCode,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          CopyableField(content: data.referralCode),
          const SizedBox(height: 12),
          Text(l10n.yourReferralLink,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          CopyableField(content: data.referralLink),
        ],
      ),
    );
  }
}

class _ApplyCodeSection extends StatefulWidget {
  @override
  __ApplyCodeSectionState createState() => __ApplyCodeSectionState();
}

class __ApplyCodeSectionState extends State<_ApplyCodeSection> {
  final TextEditingController _codeController = TextEditingController();

  Future<void> _applyCode() async {}

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final referralService = context.watch<ReferralService>();

    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.haveReferralCode, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _codeController,
                  decoration: InputDecoration(
                    hintText: l10n.enterFriendCode,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8.0),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHighest,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16.0),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: referralService.isLoading ? null : _applyCode,
                child: Text(l10n.apply),
              )
            ],
          )
        ],
      ),
    );
  }
}

class CardHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const CardHeader({super.key, required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: theme.colorScheme.primary, size: 28),
        const SizedBox(width: 12),
        Text(title, style: theme.textTheme.titleLarge),
      ],
    );
  }
}

class InfoRow extends StatelessWidget {
  final String title;
  final String value;
  const InfoRow({super.key, required this.title, required this.value});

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

class CopyableField extends StatelessWidget {
  final String content;
  const CopyableField({super.key, required this.content});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8.0),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              content,
              style: theme.textTheme.bodyLarge,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: content));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Скопировано!')),
              );
            },
            child: Icon(Icons.copy_outlined,
                size: 20, color: theme.colorScheme.primary),
          ),
        ],
      ),
    );
  }
}
