import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/referral_service.dart';
import 'package:ai_chat/src/data/services/subscription_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';

import 'profile/referral_card.dart';
import 'profile/settings_card.dart';
import 'profile/subscription_card.dart';
import 'profile/telegram_cards.dart';
import 'profile/user_id_card.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.profileTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: l10n.refreshData,
            onPressed: () {
              context.read<SubscriptionService>().fetchSubscriptionData();
              context.read<ReferralService>().fetchReferralData();

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(l10n.refreshDataMessage),
                  duration: const Duration(seconds: 1),
                ),
              );
            },
          ),
        ],
      ),
      body: ResponsiveCenter(
        maxWidth: 800,
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: const [
            SettingsCard(),
            SizedBox(height: 16),
            UserIdCard(),
            SizedBox(height: 16),
            SubscriptionCard(),
            SizedBox(height: 16),
            TelegramBotCard(),
            SizedBox(height: 16),
            TelegramLinkCard(),
            SizedBox(height: 16),
            TelegramCommunityCard(),
            SizedBox(height: 16),
            ReferralCard(),
          ],
        ),
      ),
    );
  }
}
