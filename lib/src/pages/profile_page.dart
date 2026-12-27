import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';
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
          children: const [
            QuotaCard(),
            SizedBox(height: 16),
            SettingsCard(),
            SizedBox(height: 16),
            MemoryCard(),
            SizedBox(height: 16),
            UserIdCard(),
            SizedBox(height: 16),
            TelegramBotCard(),
            SizedBox(height: 16),
            TelegramLinkCard(),
            SizedBox(height: 16),
            TelegramCommunityCard(),
            SizedBox(height: 16),
            LegalAndAccountCard(),
          ],
        ),
      ),
    );
  }
}