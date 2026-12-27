import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/models/chat_session.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:cross_promo_kit/cross_promo_kit.dart';
import 'package:material_ui/material_ui.dart';

class ChatDrawer extends StatelessWidget {
  final bool isLoading;
  final List<ChatSession> chatSessions;
  final String? selectedChatId;
  final VoidCallback onNewChat;
  final VoidCallback? onOpenOrganizer;
  final ValueChanged<String> onChatSelected;
  final Future<void> Function(String) onChatDeleted;
  final void Function(BuildContext, String) onChatLongPress;

  const ChatDrawer({
    super.key,
    required this.isLoading,
    required this.chatSessions,
    this.selectedChatId,
    required this.onNewChat,
    this.onOpenOrganizer,
    required this.onChatSelected,
    required this.onChatDeleted,
    required this.onChatLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentIcon =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;

    return Drawer(
      backgroundColor: isDark ? Colors.black : ObsidianColors.lightSoftBg,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Row(
                children: [
                  const ObsidianPixelDot(size: 11),
                  const SizedBox(width: 10),
                  Text(
                    l10n.appTitle,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: ObsidianPrimaryButton(
                onPressed: onNewChat,
                minHeight: 40,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                borderRadius: BorderRadius.circular(20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.add_rounded, size: 18),
                    const SizedBox(width: 6),
                    Text(l10n.newChat),
                  ],
                ),
              ),
            ),
            if (onOpenOrganizer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: ObsidianSurface(
                  variant: ObsidianVariant.accent,
                  borderRadius: BorderRadius.circular(16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 10,
                  ),
                  onTap: onOpenOrganizer,
                  child: Row(
                    children: [
                      Icon(
                        Icons.checklist_rounded,
                        size: 19,
                        color: accentIcon,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Мои дела',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Списки и напоминания',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 19,
                        color: accentIcon,
                      ),
                    ],
                  ),
                ),
              ),
            Divider(
              height: 1,
              color: isDark ? const Color(0x16FFFFFF) : const Color(0x1218182A),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: chatSessions.length,
                itemBuilder: (context, index) {
                  final chat = chatSessions[index];
                  final isSelected = chat.id == selectedChatId;

                  return Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                    child: ObsidianSurface(
                      variant: isSelected
                          ? ObsidianVariant.accent
                          : ObsidianVariant.neutral,
                      borderRadius: BorderRadius.circular(15),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10.5,
                      ),
                      onTap: () => onChatSelected(chat.id),
                      onLongPress: () => onChatLongPress(context, chat.id),
                      onSecondaryTap: () => onChatLongPress(context, chat.id),
                      child: Row(
                        children: [
                          Icon(
                            chat.isPinned
                                ? Icons.push_pin_rounded
                                : Icons.chat_bubble_outline_rounded,
                            size: 17,
                            color: (chat.isPinned || isSelected)
                                ? accentIcon
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              chat.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
              child: CrossPromoSlot(
                placementKey: 'chat_drawer',
                theme: CrossPromoTheme.fromContext(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
