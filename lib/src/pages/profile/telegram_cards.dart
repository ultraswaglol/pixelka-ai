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
                  if (auth.telegramLinked) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.verified_rounded,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Аккаунт Telegram подключён',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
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
                    const SizedBox(height: 8),
                  ],
                  TextButton.icon(
                    onPressed: () => _showTelegramLoginDialog(context, auth),
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: Text(
                      auth.telegramLinked
                          ? 'Войти в другой аккаунт Telegram'
                          : 'Уже есть аккаунт? Войти по коду',
                    ),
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
  final isDark = theme.brightness == Brightness.dark;
  return OutlinedButton.styleFrom(
    minimumSize: const Size.fromHeight(42),
    backgroundColor: isDark ? Colors.black : Colors.white,
    side: BorderSide(
      color: isDark
          ? const Color(0x66A78BFA)
          : const Color(0x667C4DFF),
      width: 0.9,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(15.0),
    ),
  );
}

Future<void> _showTelegramLoginDialog(
  BuildContext context,
  AuthService auth,
) async {
  final controller = TextEditingController();
  String? errorText;
  bool submitting = false;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: const Text('Вход через Telegram'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Отправьте команду /login боту @pixelkaai_bot и введите 6-значный код:',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: InputDecoration(
                    hintText: '123456',
                    border: const OutlineInputBorder(),
                    errorText: errorText,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: submitting
                    ? null
                    : () => Navigator.of(dialogContext).pop(),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        setState(() {
                          submitting = true;
                          errorText = null;
                        });
                        final err =
                            await auth.loginWithTelegramCode(controller.text);
                        if (!dialogContext.mounted) return;
                        if (err == null) {
                          Navigator.of(dialogContext).pop();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Аккаунт Telegram восстановлен!'),
                              ),
                            );
                          }
                        } else {
                          setState(() {
                            submitting = false;
                            errorText = err;
                          });
                        }
                      },
                child: submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Войти'),
              ),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
}
