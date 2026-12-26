import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/models/chat_session.dart';
import 'package:ai_chat/src/providers/chat_session_service.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

abstract class ChatScroller {
  void scrollToBottom();
}

mixin ChatLogic<T extends StatefulWidget> on State<T> implements ChatScroller {
  bool get _isMobile => MediaQuery.of(context).size.width <= 900;

  Future<void> createNewChat() async {
    final l10n = AppLocalizations.of(context)!;
    await context.read<ChatSessionService>().createNewChat(l10n.newChat);
    if (_isMobile && mounted) {
      Navigator.pop(context);
    }
  }

  void selectChat(String id) {
    context.read<ChatSessionService>().selectChat(id);
    scrollToBottom();
    if (_isMobile) {
      Navigator.pop(context);
    }
  }

  Future<void> deleteChat(String id) async {
    await context.read<ChatSessionService>().deleteChat(id);

    if (_isMobile && mounted && Scaffold.of(context).isDrawerOpen) {
      Navigator.pop(context);
    }
  }

  Future<void> renameChat(String id, String newTitle) async {
    if (newTitle.trim().isNotEmpty) {
      await context.read<ChatSessionService>().renameChat(id, newTitle);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> pinUnpinChat(String id) async {
    await context.read<ChatSessionService>().pinUnpinChat(id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> showDeleteConfirmationDialog(String id) async {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.deleteChatTitle),
        content: Text(l10n.deleteChatContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await deleteChat(id);
            },
            child: Text(l10n.delete,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ],
      ),
    );
  }

  void showRenameDialog(ChatSession chat) {
    final l10n = AppLocalizations.of(context)!;
    final renameController = TextEditingController(text: chat.title);
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.rename),
        content: TextField(
            controller: renameController,
            autofocus: true,
            decoration: InputDecoration(hintText: l10n.enterNewTitle)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.cancel)),
          TextButton(
            onPressed: () => renameChat(chat.id, renameController.text),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }

  void showChatActionsBottomSheet(BuildContext context, String chatId) {
    final sessionService = context.read<ChatSessionService>();
    ChatSession chat;
    try {
      chat = sessionService.chatSessions.firstWhere((s) => s.id == chatId);
    } catch (e) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final shortId = chat.id.length > 8 ? chat.id.substring(0, 8) : chat.id;

    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.tag_rounded),
              title: const Text('Скопировать ID чата'),
              subtitle: Text(
                shortId,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
              onTap: () {
                Clipboard.setData(ClipboardData(text: shortId));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('ID чата скопирован: $shortId'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),
            ListTile(
              leading: Icon(
                chat.isPinned ? Icons.push_pin_outlined : Icons.push_pin,
              ),
              title: Text(chat.isPinned ? l10n.unpin : l10n.pin),
              onTap: () => pinUnpinChat(chat.id),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(l10n.rename),
              onTap: () {
                Navigator.pop(ctx);
                showRenameDialog(chat);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_forever_outlined,
                  color: Theme.of(context).colorScheme.error),
              title: Text(l10n.delete,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
              onTap: () {
                Navigator.pop(ctx);
                showDeleteConfirmationDialog(chat.id);
              },
            ),
          ],
        ),
      ),
    );
  }
}