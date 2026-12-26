import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/models/chat_session.dart';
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

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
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
              child: FilledButton.icon(
                onPressed: onNewChat,
                icon: const Icon(Icons.add_rounded, size: 19),
                label: Text(l10n.newChat),
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                ),
              ),
            ),
            if (onOpenOrganizer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Material(
                  color: isDark
                      ? const Color(0xFF161324)
                      : theme.colorScheme.primary.withAlpha(16),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onOpenOrganizer,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: theme.colorScheme.primary.withAlpha(135),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.checklist_rounded,
                            size: 19,
                            color: theme.colorScheme.primary,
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
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Divider(height: 1, color: theme.dividerColor.withAlpha(120)),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: chatSessions.length,
                itemBuilder: (context, index) {
                  final chat = chatSessions[index];
                  final isSelected = chat.id == selectedChatId;

                  final borderColor = isSelected
                      ? theme.colorScheme.primary.withAlpha(185)
                      : theme.dividerColor.withAlpha(isDark ? 95 : 120);

                  final tileColor = isSelected
                      ? (isDark
                          ? const Color(0xFF161324)
                          : theme.colorScheme.primary.withAlpha(18))
                      : (isDark
                          ? const Color(0xFF111114)
                          : theme.colorScheme.surface);

                  return Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: borderColor,
                          width: isSelected ? 1.2 : 1.0,
                        ),
                        borderRadius: BorderRadius.circular(12.0),
                        color: tileColor,
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(11.0),
                          onTap: () => onChatSelected(chat.id),
                          onLongPress: () => onChatLongPress(context, chat.id),
                          onSecondaryTap: () =>
                              onChatLongPress(context, chat.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                Icon(
                                  chat.isPinned
                                      ? Icons.push_pin_rounded
                                      : Icons.chat_bubble_outline_rounded,
                                  size: 17,
                                  color: (chat.isPinned || isSelected)
                                      ? theme.colorScheme.primary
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
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
