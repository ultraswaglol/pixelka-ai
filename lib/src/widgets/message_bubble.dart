import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/settings_service.dart';
import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/providers/chat_message_service.dart';
import 'package:ai_chat/src/providers/chat_session_service.dart';
import 'package:ai_chat/src/utils/image_helper.dart';
import 'package:ai_chat/src/widgets/message_contents/audio_content.dart';
import 'package:ai_chat/src/widgets/message_contents/file_content.dart';
import 'package:ai_chat/src/widgets/message_contents/image_content.dart';
import 'package:ai_chat/src/widgets/message_contents/text_content.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessage message;

  const MessageBubble({super.key, required this.message});

  bool get _isImageMessage =>
      message.type == MessageType.image ||
      message.type == MessageType.generatedImage;

  bool get _isMobileOrWeb =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  void _saveImage(BuildContext context) {
    if (message.type == MessageType.generatedImage) {
      downloadAndSaveImage(context, message.generatedImageUrl);
    } else {
      saveLocalImage(context, message.imagePath);
    }
  }

  void _copyText(BuildContext context, String text) {
    final l10n = AppLocalizations.of(context)!;
    Clipboard.setData(ClipboardData(text: stripThinkingTag(text)));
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

  void _regenerateMessage(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    context.read<ChatMessageService>().regenerateMessage(message, l10n);
  }

  Future<void> _showEditDialog(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final messageService = context.read<ChatMessageService>();
    final controller = TextEditingController(text: message.text);

    final edited = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Редактировать сообщение'),
        content: SizedBox(
          width: 440,
          child: TextField(
            controller: controller,
            autofocus: true,
            minLines: 1,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: 'Введите исправленный текст...',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(l10n.cancel),
          ),
          ObsidianPrimaryButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              Navigator.pop(dialogCtx, text);
            },
            child: const Text('Отправить'),
          ),
        ],
      ),
    );

    controller.dispose();
    if (edited == null || edited.isEmpty) return;

    await messageService.editAndResendMessage(message, edited, l10n);
  }

  void _showMessageOptions(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isTyping = context.read<ChatMessageService>().isTyping;

    final bool canCopy = message.type == MessageType.text &&
        stripThinkingTag(message.text).isNotEmpty;
    final bool canRegenerate =
        !message.isUserMessage && message.type == MessageType.text && !isTyping;
    final bool canEdit =
        message.isUserMessage && message.type == MessageType.text && !isTyping;
    final isRemoteImage = message.type == MessageType.generatedImage;
    final saveLabel = (isRemoteImage || _isMobileOrWeb)
        ? 'Сохранить изображение'
        : 'Открыть папку';
    final saveIcon = (isRemoteImage || _isMobileOrWeb)
        ? Icons.download_rounded
        : Icons.folder_open_rounded;

    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            if (_isImageMessage)
              ListTile(
                leading: Icon(saveIcon),
                title: Text(saveLabel),
                onTap: () {
                  Navigator.pop(ctx);
                  _saveImage(context);
                },
              ),
            if (canEdit)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Редактировать'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showEditDialog(context);
                },
              ),
            if (canRegenerate)
              ListTile(
                leading: const Icon(Icons.refresh_rounded),
                title: const Text('Перегенерировать'),
                onTap: () {
                  Navigator.pop(ctx);
                  _regenerateMessage(context);
                },
              ),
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
      behavior: HitTestBehavior.translucent,
      onSecondaryTap: () => _showMessageOptions(context),
      child: settings.chatLayoutStyle == ChatLayoutStyle.messenger
          ? _buildMessengerBubble(context)
          : _buildFullWidthBubble(context),
    );
  }

  Widget _buildMessengerBubble(BuildContext context) {
    final theme = Theme.of(context);
    final isUserMessage = message.isUserMessage;
    final textColor = theme.colorScheme.onSurface;

    final screenWidth = MediaQuery.of(context).size.width;

    if (isUserMessage) {
      final maxBubbleWidth = screenWidth * 0.80;
      final cappedMaxWidth = maxBubbleWidth > 620 ? 620.0 : maxBubbleWidth;

      const userRadius = BorderRadius.only(
        topLeft: Radius.circular(20),
        topRight: Radius.circular(20),
        bottomLeft: Radius.circular(20),
        bottomRight: Radius.circular(5),
      );

      final userTile = ObsidianSurface(
        variant: ObsidianVariant.accent,
        borderRadius: userRadius,
        glowAlignment: const Alignment(0.75, -1.0),
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 7),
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
      );

      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: cappedMaxWidth),
          child: IntrinsicWidth(child: userTile),
        ),
      );
    }

    // Гибрид D × B: бесшовный ответ Пиксельки без внешней коробки,
    // с верхним градиентным лучом и мягким растворяющимся свечением.
    final genDuration = extractGenerationDuration(message.text);
    final durationLabel =
        genDuration != null ? formatGenerationDuration(genDuration) : null;

    return ObsidianSeamlessBotContainer(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ObsidianPixelBadge(durationLabel: durationLabel),
          const SizedBox(height: 8),
          _buildMessageContent(context, textColor),
          _buildBottomWidget(context, textColor, isMessenger: true),
        ],
      ),
    );
  }

  Widget _buildFullWidthBubble(BuildContext context) {
    final theme = Theme.of(context);
    final isUserMessage = message.isUserMessage;
    final textColor = theme.colorScheme.onSurface;
    final genDuration =
        !isUserMessage ? extractGenerationDuration(message.text) : null;
    final durationLabel =
        genDuration != null ? formatGenerationDuration(genDuration) : null;

    return ObsidianSurface(
      variant: isUserMessage ? ObsidianVariant.accent : ObsidianVariant.neutral,
      borderRadius: BorderRadius.circular(18),
      glowAlignment: isUserMessage
          ? const Alignment(0.7, -1.0)
          : const Alignment(-0.5, -1.0),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.fromLTRB(15, 12, 15, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isUserMessage) ...[
            ObsidianPixelBadge(durationLabel: durationLabel),
            const SizedBox(height: 8),
          ],
          _buildMessageContent(context, textColor),
          _buildBottomWidget(context, textColor, isMessenger: false),
        ],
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
          return SelectionArea(
            child: Text(
              message.text,
              style: TextStyle(
                color: color,
                fontSize: theme.textTheme.bodyLarge!.fontSize!,
                height: theme.textTheme.bodyLarge!.height!,
              ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metaColor = isDark
        ? const Color(0xFF747482)
        : const Color(0xFF86869A);
    final userTimeColor = isDark
        ? ObsidianColors.lavender
        : ObsidianColors.primary;
    final timeStr = DateFormat('HH:mm').format(message.timestamp);

    final timeWidget = Text(
      timeStr,
      style: TextStyle(
        color: message.isUserMessage ? userTimeColor : metaColor,
        fontSize: 11,
        fontWeight: message.isUserMessage ? FontWeight.w600 : FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    final isTyping = context.select((ChatMessageService s) => s.isTyping);

    final moreButton = SizedBox(
      width: 24,
      height: 24,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 16,
        icon: Icon(Icons.more_horiz_rounded, color: metaColor),
        onPressed: () => _showMessageOptions(context),
      ),
    );

    if (message.isUserMessage) {
      final showEdit = message.type == MessageType.text;
      return Padding(
        padding: EdgeInsets.only(top: isMessenger ? 4.0 : 6.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            timeWidget,
            if (showEdit) ...[
              const SizedBox(width: 4),
              _buildEditButton(context, metaColor, isTyping),
            ],
            moreButton,
          ],
        ),
      );
    }

    final showCopy = message.type == MessageType.text &&
        stripThinkingTag(message.text).isNotEmpty;
    final showSaveImage = _isImageMessage;
    final showRegenerate = message.type == MessageType.text;

    return Padding(
      padding: EdgeInsets.only(top: isMessenger ? 9.0 : 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showCopy) _buildCopyButton(context, metaColor),
              if (showSaveImage) _buildSaveImageButton(context, metaColor),
              if (showRegenerate)
                _buildRegenerateButton(context, metaColor, isTyping),
              moreButton,
            ],
          ),
          timeWidget,
        ],
      ),
    );
  }

  Widget _buildEditButton(
    BuildContext context,
    Color iconColor,
    bool isTyping,
  ) {
    return SizedBox(
      width: 24,
      height: 24,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 15,
        tooltip: 'Редактировать',
        icon: Icon(
          Icons.edit_outlined,
          color: isTyping ? iconColor.withAlpha(80) : iconColor,
        ),
        onPressed: isTyping ? null : () => _showEditDialog(context),
      ),
    );
  }

  Widget _buildCopyButton(BuildContext context, Color iconColor) {
    return SizedBox(
      width: 26,
      height: 26,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 15,
        tooltip: 'Копировать',
        icon: Icon(Icons.content_copy_outlined, color: iconColor),
        onPressed: () => _copyText(context, message.text),
      ),
    );
  }

  Widget _buildSaveImageButton(BuildContext context, Color iconColor) {
    final isRemote = message.type == MessageType.generatedImage;
    final useDownloadIcon = isRemote || _isMobileOrWeb;
    return SizedBox(
      width: 26,
      height: 26,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 16,
        tooltip: useDownloadIcon ? 'Сохранить' : 'Открыть папку',
        icon: Icon(
          useDownloadIcon
              ? Icons.download_rounded
              : Icons.folder_open_rounded,
          color: iconColor,
        ),
        onPressed: () => _saveImage(context),
      ),
    );
  }

  Widget _buildRegenerateButton(
    BuildContext context,
    Color iconColor,
    bool isTyping,
  ) {
    return SizedBox(
      width: 26,
      height: 26,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 16,
        tooltip: 'Перегенерировать',
        icon: Icon(
          Icons.refresh_rounded,
          color: isTyping ? iconColor.withAlpha(80) : iconColor,
        ),
        onPressed: isTyping ? null : () => _regenerateMessage(context),
      ),
    );
  }
}
