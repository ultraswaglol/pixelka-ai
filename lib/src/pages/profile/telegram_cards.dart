import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:ai_chat/src/utils/launcher_helper.dart';

class TelegramBotCard extends StatelessWidget {
  const TelegramBotCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    const botUrl = "https://t.me/pixelkaai_bot";

    return Container(
      decoration: _cardDecoration(theme),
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
                  icon: Icons.telegram,
                  title: l10n.telegramBot,
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.telegramBotSubtitle,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  icon: const Icon(Icons.open_in_new, size: 20),
                  label: Text(l10n.open),
                  onPressed: () => launchUrlHelper(context, botUrl),
                  style: _buttonStyle(),
                ),
              ],
            ),
          ),
        ),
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

    return Container(
      decoration: _cardDecoration(theme),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardHeader(
                  icon: Icons.link_rounded,
                  title: l10n.telegramLink,
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.telegramLinkSubtitle,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                Consumer<AuthService>(
                  builder: (context, auth, child) {
                    if (auth.isConnectionCodeLoading) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final command = '/connect ${auth.connectionCode ?? '...'}';
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CopyableField(content: command),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: auth.refreshConnectionCode,
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                              width: 1,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12.0),
                            ),
                          ),
                          child: Text(l10n.getNewCode),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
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
    const supportUrl = "https://t.me/Pixelka_Support_bot";

    return Container(
      decoration: _cardDecoration(theme),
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
                  icon: Icons.groups_rounded,
                  title: l10n.communityTitle,
                ),
                const SizedBox(height: 8),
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
                  style: _buttonStyle(),
                ),
                const SizedBox(height: 8),
                // Кнопка Поддержки
                OutlinedButton.icon(
                  icon: const Icon(Icons.support_agent_rounded, size: 20),
                  label: Text(l10n.supportLink),
                  onPressed: () => launchUrlHelper(context, supportUrl),
                  style: _buttonStyle(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

BoxDecoration _cardDecoration(ThemeData theme) {
  return BoxDecoration(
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
  );
}

ButtonStyle _buttonStyle() {
  return OutlinedButton.styleFrom(
    minimumSize: const Size.fromHeight(48),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12.0),
    ),
  );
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

class CopyableField extends StatelessWidget {
  final String content;
  const CopyableField({super.key, required this.content});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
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
              style:
                  theme.textTheme.bodyLarge?.copyWith(fontFamily: 'monospace'),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: content));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.commandCopied)),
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
