import 'package:ai_chat/src/data/services/settings_service.dart';
import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/providers/chat_session_service.dart';
import 'package:ai_chat/src/widgets/message_contents/audio_content.dart';
import 'package:ai_chat/src/widgets/message_contents/file_content.dart';
import 'package:ai_chat/src/widgets/message_contents/image_content.dart';
import 'package:ai_chat/src/widgets/message_contents/text_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:provider/provider.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessage message;

  const MessageBubble({super.key, required this.message});

  void _copyText(BuildContext context, String text) {
    final l10n = AppLocalizations.of(context)!;
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.copiedToClipboard),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _deleteMessage(BuildContext context) {
    final sessionService = context.read<ChatSessionService>();
    final chatId = sessionService.selectedChatId;
    if (chatId != null) {
      sessionService.deleteMessage(chatId, message);
    }
  }

  void _showMessageOptions(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    final bool canCopy = message.type == MessageType.text;

    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            if (canCopy)
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Копировать'),
                onTap: () {
                  Navigator.pop(ctx);
                  _copyText(context, message.text);
                },
              ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded,
                  color: theme.colorScheme.error),
              title: Text(l10n.delete,
                  style: TextStyle(color: theme.colorScheme.error)),
              onTap: () {
                Navigator.pop(ctx);
                _deleteMessage(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();

    return GestureDetector(
      onLongPress: () => _showMessageOptions(context),
      child: settings.chatLayoutStyle == ChatLayoutStyle.messenger
          ? _buildMessengerBubble(context)
          : _buildFullWidthBubble(context),
    );
  }

  Widget _buildMessengerBubble(BuildContext context) {
    final theme = Theme.of(context);
    final isUserMessage = message.isUserMessage;

    final cardColor = theme.colorScheme.surface;
    final borderColor = isUserMessage
        ? theme.colorScheme.primary
        : theme.dividerColor.withAlpha(128);
    final textColor = theme.colorScheme.onSurface;

    const bubbleRadius = Radius.circular(20.0);
    final borderRadius = BorderRadius.only(
      topLeft: bubbleRadius,
      topRight: bubbleRadius,
      bottomLeft: isUserMessage ? bubbleRadius : const Radius.circular(4),
      bottomRight: isUserMessage ? const Radius.circular(4) : bubbleRadius,
    );

    final screenWidth = MediaQuery.of(context).size.width;
    final maxBubbleWidth = screenWidth * 0.70;

    return Align(
      alignment: isUserMessage ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxBubbleWidth > 600 ? 600 : maxBubbleWidth,
        ),
        child: IntrinsicWidth(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: borderRadius,
              border: Border.all(color: borderColor, width: 1.5),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _buildMessageContent(context, textColor),
                  ),
                  _buildBottomWidget(context, textColor, isMessenger: true),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFullWidthBubble(BuildContext context) {
    final theme = Theme.of(context);
    final isUserMessage = message.isUserMessage;

    final cardColor = theme.colorScheme.surface;
    final borderColor = isUserMessage
        ? theme.colorScheme.primary
        : theme.dividerColor.withAlpha(128);
    final textColor = theme.colorScheme.onSurface;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildMessageContent(context, textColor),
            Align(
              alignment: Alignment.centerRight,
              child: _buildBottomWidget(context, textColor, isMessenger: false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageContent(BuildContext context, Color color) {
    final theme = Theme.of(context);

    switch (message.type) {
      case MessageType.text:
        if (message.audioPath != null && message.audioPath!.isNotEmpty) {
          return AudioContent(message: message, onBubbleColor: color);
        }

        if (message.isUserMessage) {
          return Text(
            message.text,
            style: TextStyle(
              color: color,
              fontSize: theme.textTheme.bodyLarge!.fontSize!,
              height: theme.textTheme.bodyLarge!.height!,
            ),
          );
        }
        return TextContent(message: message, onBubbleColor: color);

      case MessageType.image:
      case MessageType.generatedImage:
        return ImageContent(message: message, onBubbleColor: color);
      case MessageType.file:
        return FileContent(message: message, onBubbleColor: color);
    }
  }

  Widget _buildBottomWidget(BuildContext context, Color color,
      {bool isMessenger = false}) {
    final metaColor = color.withAlpha(178);
    final timeWidget = Text(
      DateFormat('HH:mm').format(message.timestamp),
      style: TextStyle(color: metaColor, fontSize: 11),
    );

    final padding = EdgeInsets.only(
      left: 8.0,
      top: isMessenger ? 2.0 : 4.0,
    );

    if (message.isUserMessage) {
      return Padding(
        padding: padding,
        child: timeWidget,
      );
    }

    return Padding(
      padding: padding,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          timeWidget,
          const SizedBox(width: 8),
          _buildCopyButton(context, metaColor),
        ],
      ),
    );
  }

  Widget _buildCopyButton(BuildContext context, Color iconColor) {
    final l10n = AppLocalizations.of(context)!;
    String markdownToPlainText(String markdown) {
      final html = md.markdownToHtml(markdown);
      return html.replaceAll(RegExp(r'<[^>]*>'), '').trim();
    }

    return SizedBox(
      width: 28,
      height: 28,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 16,
        icon: Icon(Icons.content_copy_outlined, color: iconColor),
        onPressed: () {
          final plainText = markdownToPlainText(message.text);
          Clipboard.setData(ClipboardData(text: plainText));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.copiedToClipboard),
              duration: const Duration(seconds: 2),
            ),
          );
        },
      ),
    );
  }
}
