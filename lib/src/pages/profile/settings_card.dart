import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/settings_service.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'shared/profile_shared_widgets.dart';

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

    return ProfileSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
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
                        child: CircularProgressIndicator(strokeWidth: 2)));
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
      title: Text(
        title,
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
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

class _SegmentOption<T> {
  final T value;
  final IconData icon;
  final String label;

  const _SegmentOption({
    required this.value,
    required this.icon,
    required this.label,
  });
}

class _ObsidianSegmentedControl<T> extends StatelessWidget {
  final List<_SegmentOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onChanged;
  final bool vertical;

  const _ObsidianSegmentedControl({
    required this.options,
    required this.selectedValue,
    required this.onChanged,
    this.vertical = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final containerBg = isDark ? Colors.black : const Color(0xFFF4F4F9);
    final containerBorder =
        isDark ? const Color(0x29FFFFFF) : const Color(0x1A18182A);
    final inactiveColor =
        isDark ? const Color(0xFF9E9EAE) : const Color(0xFF5C5C70);

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: containerBorder, width: isDark ? 0.85 : 1.0),
      ),
      child: Row(
        children: options.map((option) {
          final isSelected = option.value == selectedValue;
          final fgColor = isSelected ? Colors.white : inactiveColor;

          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(option.value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 170),
                curve: Curves.easeOut,
                padding: EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: vertical ? 7 : 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: isSelected
                      ? LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: isDark
                              ? const [
                                  ObsidianColors.primaryGradTop,
                                  ObsidianColors.primaryGradBottom,
                                ]
                              : const [
                                  ObsidianColors.primaryGradTop,
                                  ObsidianColors.primaryDeep,
                                ],
                        )
                      : null,
                  border: isSelected
                      ? Border.all(
                          color: Colors.white.withAlpha(isDark ? 65 : 40),
                          width: 0.6,
                        )
                      : null,
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: ObsidianColors.primary
                                .withAlpha(isDark ? 55 : 70),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: vertical
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(option.icon, size: 16.5, color: fgColor),
                          const SizedBox(height: 3),
                          Text(
                            option.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.15,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: fgColor,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(option.icon, size: 16, color: fgColor),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              option.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.15,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: fgColor,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          );
        }).toList(),
      ),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.theme,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
        const SizedBox(height: 9),
        _ObsidianSegmentedControl<ThemeMode>(
          selectedValue: currentTheme,
          onChanged: onChanged,
          options: [
            _SegmentOption(
              value: ThemeMode.system,
              icon: Icons.brightness_auto_outlined,
              label: l10n.themeSystem,
            ),
            _SegmentOption(
              value: ThemeMode.light,
              icon: Icons.light_mode_outlined,
              label: l10n.themeLight,
            ),
            _SegmentOption(
              value: ThemeMode.dark,
              icon: Icons.dark_mode_outlined,
              label: l10n.themeDark,
            ),
          ],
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
    final isDark = theme.brightness == Brightness.dark;
    final supportedLocales = {
      null: l10n.languageSystem,
      const Locale('en'): l10n.languageEnglish,
      const Locale('ru'): l10n.languageRussian,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.language,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
        const SizedBox(height: 9),
        DropdownButtonFormField<Locale?>(
          initialValue: currentLocale,
          dropdownColor: isDark ? const Color(0xFF0A0A0F) : Colors.white,
          items: supportedLocales.entries.map((entry) {
            return DropdownMenuItem<Locale?>(
              value: entry.key,
              child: Text(entry.value),
            );
          }).toList(),
          onChanged: onChanged,
          decoration: InputDecoration(
            filled: true,
            fillColor: isDark ? Colors.black : const Color(0xFFFAFBFD),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide(
                color: isDark
                    ? const Color(0x26FFFFFF)
                    : const Color(0x1C18182A),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide(
                color: isDark
                    ? ObsidianColors.lavender
                    : ObsidianColors.primary,
                width: 1.4,
              ),
            ),
          ),
          borderRadius: BorderRadius.circular(13),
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
        Text(
          l10n.chatStyle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
        const SizedBox(height: 9),
        _ObsidianSegmentedControl<ChatLayoutStyle>(
          selectedValue: currentLayoutStyle,
          onChanged: onChanged,
          vertical: false,
          options: [
            _SegmentOption(
              value: ChatLayoutStyle.messenger,
              icon: Icons.chat_bubble_outline,
              label: l10n.chatStyleMessenger,
            ),
            _SegmentOption(
              value: ChatLayoutStyle.fullWidth,
              icon: Icons.view_agenda_outlined,
              label: l10n.chatStyleCards,
            ),
          ],
        ),
      ],
    );
  }
}
