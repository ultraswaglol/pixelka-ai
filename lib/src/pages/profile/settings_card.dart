import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/settings_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key});

  Future<void> _handleAutoExecuteToggle(
    BuildContext context,
    SettingsService settings,
    bool enable,
  ) async {
    if (!enable) {
      await settings.setAutoExecuteActions(false);
      return;
    }

    if (settings.hasSeenAutoExecuteWarning) {
      await settings.setAutoExecuteActions(true);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        return AlertDialog(
          icon: Icon(
            Icons.warning_amber_rounded,
            color: Colors.amber.shade700,
            size: 36,
          ),
          title: const Text('Режим автовыполнения'),
          content: const SizedBox(
            width: 420,
            child: Text(
              'В этом режиме Пикселька будет выполнять действия на устройстве '
              '(открывать ссылки и карты, ставить таймеры и будильники, проверять '
              'сеть, а на компьютере — запускать команды терминала) автоматически, '
              'без вашего подтверждения.\n\n'
              'ИИ может ошибиться или неверно понять запрос. Потенциально опасные '
              'команды (sudo, удаление системных файлов и т.п.) всё равно потребуют '
              'ручного подтверждения, но ответственность за включение режима лежит на вас.\n\n'
              'Отключить автовыполнение можно в любой момент здесь в настройках.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Понимаю риски, включить'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await settings.markAutoExecuteWarningSeen();
      await settings.setAutoExecuteActions(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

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
                  icon: Icons.settings_outlined,
                  title: l10n.settings,
                ),
                const SizedBox(height: 16),
                Consumer<SettingsService>(
                  builder: (context, settings, child) {
                    if (settings.isLoading) {
                      return const SizedBox(
                          height: 50,
                          child: Center(
                              child:
                                  CircularProgressIndicator(strokeWidth: 2)));
                    }
                    return _ThemeSelector(
                      currentTheme: settings.themeMode,
                      onChanged: settings.setThemeMode,
                    );
                  },
                ),
                const Divider(height: 24),
                Consumer<SettingsService>(
                  builder: (context, settings, child) {
                    if (settings.isLoading) return const SizedBox.shrink();
                    return _LanguageSelector(
                      currentLocale: settings.locale,
                      onChanged: settings.setLocale,
                    );
                  },
                ),
                const Divider(height: 24),
                Consumer<SettingsService>(
                  builder: (context, settings, child) {
                    if (settings.isLoading) return const SizedBox.shrink();
                    return _ChatLayoutStyleSelector(
                      currentLayoutStyle: settings.chatLayoutStyle,
                      onChanged: settings.setChatLayoutStyle,
                    );
                  },
                ),
                const Divider(height: 24),
                Consumer<SettingsService>(
                  builder: (context, settings, child) {
                    if (settings.isLoading) return const SizedBox.shrink();
                    return _SettingsSwitchTile(
                      title: l10n.voiceResponses,
                      subtitle: l10n.voiceResponsesSubtitle,
                      value: settings.responseMode == ResponseMode.voice,
                      onChanged: (value) {
                        settings.setResponseMode(
                            value ? ResponseMode.voice : ResponseMode.text);
                      },
                    );
                  },
                ),
                const Divider(height: 24),
                Consumer<SettingsService>(
                  builder: (context, settings, child) {
                    if (settings.isLoading) return const SizedBox.shrink();
                    return _SettingsSwitchTile(
                      title: 'Режим размышлений',
                      subtitle:
                          'Модель сначала продумывает ответ. Полезно для сложных задач, но отвечает дольше.',
                      value: settings.thinkingModeEnabled,
                      onChanged: settings.setThinkingMode,
                    );
                  },
                ),
                const Divider(height: 24),
                Consumer<SettingsService>(
                  builder: (context, settings, child) {
                    if (settings.isLoading) return const SizedBox.shrink();
                    return _SettingsSwitchTile(
                      title: 'Автовыполнение действий',
                      subtitle:
                          'Агент запускает действия на устройстве и команды сразу, без кнопки подтверждения.',
                      value: settings.autoExecuteActions,
                      onChanged: (value) =>
                          _handleAutoExecuteToggle(context, settings, value),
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

class _CardHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const _CardHeader({required this.icon, required this.title});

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

class _SettingsSwitchTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _SettingsSwitchTile({
    required this.title,
    required this.subtitle,
    required this.value,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SwitchListTile(
      title: Text(title, style: theme.textTheme.bodyLarge),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodySmall
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
      value: value,
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
    );
  }
}

class _ThemeSelector extends StatelessWidget {
  final ThemeMode currentTheme;
  final ValueChanged<ThemeMode> onChanged;

  const _ThemeSelector({required this.currentTheme, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    Widget buildSegmentLabel(IconData icon, String label) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20),
            const SizedBox(height: 4),
            Text(label, maxLines: 1),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.theme, style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        SegmentedButton<ThemeMode>(
          segments: [
            ButtonSegment<ThemeMode>(
              value: ThemeMode.system,
              label: buildSegmentLabel(
                  Icons.brightness_auto_outlined, l10n.themeSystem),
            ),
            ButtonSegment<ThemeMode>(
              value: ThemeMode.light,
              label:
                  buildSegmentLabel(Icons.light_mode_outlined, l10n.themeLight),
            ),
            ButtonSegment<ThemeMode>(
              value: ThemeMode.dark,
              label:
                  buildSegmentLabel(Icons.dark_mode_outlined, l10n.themeDark),
            ),
          ],
          selected: {currentTheme},
          onSelectionChanged: (selection) => onChanged(selection.first),
          style: SegmentedButton.styleFrom(
            selectedForegroundColor: theme.colorScheme.onPrimary,
            selectedBackgroundColor: theme.colorScheme.primary,
            foregroundColor: theme.colorScheme.onSurfaceVariant,
          ),
          showSelectedIcon: false,
        ),
      ],
    );
  }
}

class _LanguageSelector extends StatelessWidget {
  final Locale? currentLocale;
  final ValueChanged<Locale?> onChanged;

  const _LanguageSelector({this.currentLocale, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final supportedLocales = {
      null: l10n.languageSystem,
      const Locale('en'): l10n.languageEnglish,
      const Locale('ru'): l10n.languageRussian,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.language, style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        DropdownButtonFormField<Locale?>(
          initialValue: currentLocale,
          items: supportedLocales.entries.map((entry) {
            return DropdownMenuItem<Locale?>(
              value: entry.key,
              child: Text(entry.value),
            );
          }).toList(),
          onChanged: onChanged,
          decoration: InputDecoration(
            border: InputBorder.none,
            filled: true,
            fillColor: theme.colorScheme.surfaceContainerHighest,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  BorderSide(color: theme.colorScheme.primary, width: 1.5),
            ),
          ),
          borderRadius: BorderRadius.circular(12),
        ),
      ],
    );
  }
}

class _ChatLayoutStyleSelector extends StatelessWidget {
  final ChatLayoutStyle currentLayoutStyle;
  final ValueChanged<ChatLayoutStyle> onChanged;

  const _ChatLayoutStyleSelector(
      {required this.currentLayoutStyle, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.chatStyle, style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        SegmentedButton<ChatLayoutStyle>(
          segments: [
            ButtonSegment<ChatLayoutStyle>(
              value: ChatLayoutStyle.messenger,
              label: Text(l10n.chatStyleMessenger),
              icon: const Icon(Icons.chat_bubble_outline),
            ),
            ButtonSegment<ChatLayoutStyle>(
              value: ChatLayoutStyle.fullWidth,
              label: Text(l10n.chatStyleCards),
              icon: const Icon(Icons.view_agenda_outlined),
            ),
          ],
          selected: {currentLayoutStyle},
          onSelectionChanged: (selection) => onChanged(selection.first),
          style: SegmentedButton.styleFrom(
            selectedForegroundColor: theme.colorScheme.onPrimary,
            selectedBackgroundColor: theme.colorScheme.primary,
            foregroundColor: theme.colorScheme.onSurfaceVariant,
          ),
          showSelectedIcon: false,
        ),
      ],
    );
  }
}