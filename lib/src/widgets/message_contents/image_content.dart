import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/utils/image_helper.dart';
import 'package:ai_chat/src/utils/local_image/local_image.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class ImageContent extends StatelessWidget {
  final ChatMessage message;
  final Color onBubbleColor;

  const ImageContent({
    super.key,
    required this.message,
    required this.onBubbleColor,
  });

  bool get _isMobileOrWeb =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  Widget _buildErrorPlaceholder(BuildContext context) {
    return Container(
      width: 240,
      height: 160,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Center(
        child: Icon(Icons.broken_image_outlined, size: 40),
      ),
    );
  }

  Widget _buildImageWidget(BuildContext context, {BoxFit fit = BoxFit.cover}) {
    if (message.type == MessageType.generatedImage &&
        message.generatedImageUrl != null &&
        message.generatedImageUrl!.isNotEmpty) {
      return Image.network(
        message.generatedImageUrl!,
        fit: fit,
        errorBuilder: (ctx, _, _) => _buildErrorPlaceholder(ctx),
      );
    }

    final path = message.imagePath;
    if (path != null && path.isNotEmpty) {
      return buildLocalImage(
        path,
        fit: fit,
        errorBuilder: (ctx, _, _) => _buildErrorPlaceholder(ctx),
      );
    }

    return _buildErrorPlaceholder(context);
  }

  void _handleSave(BuildContext context) {
    if (message.type == MessageType.generatedImage) {
      downloadAndSaveImage(context, message.generatedImageUrl);
    } else {
      saveLocalImage(context, message.imagePath);
    }
  }

  void _openFullScreen(BuildContext context) {
    final isRemote = message.type == MessageType.generatedImage;
    final saveTooltip =
        (isRemote || _isMobileOrWeb) ? 'Сохранить' : 'Открыть папку';
    final saveIcon = (isRemote || _isMobileOrWeb)
        ? Icons.download_rounded
        : Icons.folder_open_rounded;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _buildImageWidget(ctx, fit: BoxFit.contain),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      tooltip: saveTooltip,
                      icon: Icon(saveIcon, color: Colors.white),
                      onPressed: () => _handleSave(ctx),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      tooltip: 'Закрыть',
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasCaption = message.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () => _openFullScreen(context),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 320,
                maxHeight: 320,
              ),
              child: _buildImageWidget(context, fit: BoxFit.cover),
            ),
          ),
        ),
        if (hasCaption) ...[
          const SizedBox(height: 8),
          SelectionArea(
            child: Text(
              message.text,
              style: TextStyle(
                color: onBubbleColor,
                fontSize: theme.textTheme.bodyLarge?.fontSize ?? 16,
                height: theme.textTheme.bodyLarge?.height ?? 1.4,
              ),
            ),
          ),
        ],
      ],
    );
  }
}