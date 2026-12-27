import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';
import 'package:cross_promo_kit/cross_promo_kit.dart';
import 'package:material_ui/material_ui.dart';

import 'profile/delete_account_card.dart';
import 'profile/memory_card.dart';
import 'profile/quota_card.dart';
import 'profile/settings_card.dart';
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
      ),
      body: ResponsiveCenter(
        maxWidth: 800,
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            const QuotaCard(),
            const SizedBox(height: 16),
            const SettingsCard(),
            const SizedBox(height: 16),
            const MemoryCard(),
            const SizedBox(height: 16),
            CrossPromoSlot(
              placementKey: 'profile_hub',
              theme: CrossPromoTheme.fromContext(context),
            ),
            const SizedBox(height: 16),
            const UserIdCard(),
            const SizedBox(height: 16),
            const TelegramBotCard(),
            const SizedBox(height: 16),
            const TelegramLinkCard(),
            const SizedBox(height: 16),
            const TelegramCommunityCard(),
            const SizedBox(height: 16),
            const LegalAndAccountCard(),
          ],
        ),
      ),
    );
  }
}