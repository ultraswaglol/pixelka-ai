import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:ai_chat/src/utils/launcher_helper.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'shared/profile_shared_widgets.dart';

class TelegramBotCard extends StatelessWidget {
  const TelegramBotCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    const botUrl = "https://t.me/pixelkaai_bot";

    return ProfileSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
            icon: Icons.telegram,
            title: l10n.telegramBot,
          ),
          const SizedBox(height: 10),
          Text(
            l10n.telegramBotSubtitle,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.open_in_new_rounded, size: 19),
            label: Text(l10n.open),
            onPressed: () => launchUrlHelper(context, botUrl),
            style: _buttonStyle(theme),
          ),
        ],
      ),
    );
  }
}

class TelegramLinkCard extends StatelessWidget {
  const TelegramLinkCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return ProfileSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(
            icon: Icons.link_rounded,
            title: l10n.telegramLink,
          ),
          const SizedBox(height: 10),
          Text(
            l10n.telegramLinkSubtitle,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Consumer<AuthService>(
            builder: (context, auth, child) {
              if (auth.isConnectionCodeLoading) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              }

              final command = '/connect ${auth.connectionCode ?? '...'}';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CopyableField(
                    content: command,
                    snackbarMessage: l10n.commandCopied,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: auth.refreshConnectionCode,
                    style: _buttonStyle(theme),
                    child: Text(l10n.getNewCode),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class TelegramCommunityCard extends StatelessWidget {
  const TelegramCommunityCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    const channelUrl = "https://t.me/pixelka_assistant";

    return ProfileSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
            icon: Icons.groups_rounded,
            title: l10n.communityTitle,
          ),
          const SizedBox(height: 10),
          Text(
            l10n.communitySubtitle,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.campaign_rounded, size: 20),
            label: Text(l10n.channelLink),
            onPressed: () => launchUrlHelper(context, channelUrl),
            style: _buttonStyle(theme),
          ),
        ],
      ),
    );
  }
}

ButtonStyle _buttonStyle(ThemeData theme) {
  return OutlinedButton.styleFrom(
    minimumSize: const Size.fromHeight(46),
    side: BorderSide(
      color: theme.colorScheme.primary.withAlpha(110),
      width: 1,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12.0),
    ),
  );
}
