import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/models/chat_session.dart';
import 'package:material_ui/material_ui.dart';

class ChatDrawer extends StatelessWidget {
  final bool isLoading;
  final List<ChatSession> chatSessions;
  final String? selectedChatId;
  final VoidCallback onNewChat;
  final ValueChanged<String> onChatSelected;
  final Future<void> Function(String) onChatDeleted;
  final void Function(BuildContext, String) onChatLongPress;

  const ChatDrawer({
    super.key,
    required this.isLoading,
    required this.chatSessions,
    this.selectedChatId,
    required this.onNewChat,
    required this.onChatSelected,
    required this.onChatDeleted,
    required this.onChatLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: OutlinedButton.icon(
                onPressed: onNewChat,
                icon: const Icon(Icons.add_rounded),
                label: Text(l10n.newChat),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: chatSessions.length,
                itemBuilder: (context, index) {
                  final chat = chatSessions[index];
                  final isSelected = chat.id == selectedChatId;

                  final borderColor = isSelected
                      ? theme.colorScheme.primary
                      : theme.dividerColor.withAlpha(128);

                  final tileColor = isSelected
                      ? theme.colorScheme.primary.withAlpha(31)
                      : Colors.transparent;

                  return Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: borderColor, width: 1.5),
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
                                horizontal: 16, vertical: 14),
                            child: Row(
                              children: [
                                Icon(
                                  chat.isPinned
                                      ? Icons.push_pin_rounded
                                      : Icons.chat_bubble_outline_rounded,
                                  size: 19,
                                  color: chat.isPinned
                                      ? theme.colorScheme.primary
                                      : null,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    chat.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyLarge,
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