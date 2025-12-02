import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/utils/image_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class ImageContent extends StatelessWidget {
  final ChatMessage message;
  final Color onBubbleColor;

  const ImageContent(
      {super.key, required this.message, required this.onBubbleColor});

  @override
  Widget build(BuildContext context) {
    if (message.type == MessageType.generatedImage) {
      return _buildGeneratedImage(context);
    }
    return _buildUserImage(context);
  }

  Widget _buildUserImage(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(20),
        topRight: Radius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (kIsWeb)
            Image.network(message.imagePath!)
          else
            Container(
              height: 200,
              width: 200,
              color: Colors.grey[300],
              child: const Center(child: Icon(Icons.image, size: 50)),
            ),
          if (message.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Text(
                message.text,
                style: TextStyle(color: onBubbleColor),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGeneratedImage(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    if (message.generatedImageUrl == null ||
        message.generatedImageUrl!.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Text("[${l10n.errorImageURLMissing}]",
            style: TextStyle(
                color: theme.colorScheme.error, fontStyle: FontStyle.italic)),
      );
    }

    return GestureDetector(
      onLongPress: () {
        showModalBottomSheet(
          context: context,
          builder: (ctx) => Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: Text(l10n.downloadingImage.replaceAll("...", "")),
                onTap: () {
                  Navigator.pop(ctx);
                  downloadAndSaveImage(context, message.generatedImageUrl);
                },
              ),
            ],
          ),
        );
      },
      child: ClipRRect(
        borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(20), topRight: Radius.circular(20)),
        child: Image.network(
          message.generatedImageUrl!,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32.0),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                ),
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) {
            return Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline,
                      color: theme.colorScheme.error, size: 20),
                  const SizedBox(width: 8),
                  Text(l10n.errorDownloading,
                      style: TextStyle(
                          color: theme.colorScheme.onSurface.withAlpha(178))),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
