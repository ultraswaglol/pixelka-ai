import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/pages/web_view_page.dart';
import 'package:ai_chat/src/utils/launcher_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class FileContent extends StatelessWidget {
  final ChatMessage message;
  final Color onBubbleColor;

  const FileContent({
    super.key,
    required this.message,
    required this.onBubbleColor,
  });

  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  IconData _resolveFileIcon(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) return Icons.picture_as_pdf_outlined;
    if (lower.endsWith('.xlsx') ||
        lower.endsWith('.xls') ||
        lower.endsWith('.csv')) {
      return Icons.table_chart_outlined;
    }
    if (lower.endsWith('.docx') || lower.endsWith('.doc')) {
      return Icons.description_outlined;
    }
    if (lower.endsWith('.py') ||
        lower.endsWith('.dart') ||
        lower.endsWith('.js') ||
        lower.endsWith('.ts') ||
        lower.endsWith('.json') ||
        lower.endsWith('.html') ||
        lower.endsWith('.css') ||
        lower.endsWith('.sql') ||
        lower.endsWith('.sh')) {
      return Icons.code_rounded;
    }
    return Icons.insert_drive_file_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final fileName = message.fileName ?? l10n.unnamedFile;
    final fileUrl = message.fileUrl;
    final isRemoteUrl = fileUrl != null &&
        (fileUrl.startsWith('http://') || fileUrl.startsWith('https://'));
    final promptText = message.text.trim();

    final fileIcon = _resolveFileIcon(fileName);

    void openRemoteFile() {
      final scaffoldMessenger = ScaffoldMessenger.of(context);
      if (!isRemoteUrl) {
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: Text(l10n.errorLinkEmpty),
            backgroundColor: theme.colorScheme.error,
          ),
        );
        return;
      }
      if (_isMobile) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => WebViewPage(
              url: fileUrl,
              title: fileName,
            ),
          ),
        );
      } else {
        launchUrlHelper(context, fileUrl);
      }
    }

    final fileTile = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: onBubbleColor.withAlpha(18),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: onBubbleColor.withAlpha(35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(fileIcon, size: 22, color: onBubbleColor.withAlpha(210)),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              fileName,
              style: TextStyle(
                color: onBubbleColor,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isRemoteUrl) ...[
            const SizedBox(width: 6),
            IconButton(
              icon: Icon(
                Icons.download_rounded,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              tooltip: l10n.openFile,
              onPressed: openRemoteFile,
              visualDensity: VisualDensity.compact,
            ),
          ],
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        isRemoteUrl
            ? InkWell(
                onTap: openRemoteFile,
                borderRadius: BorderRadius.circular(10),
                child: fileTile,
              )
            : fileTile,
        if (promptText.isNotEmpty) ...[
          const SizedBox(height: 8),
          SelectionArea(
            child: Text(
              promptText,
              style: TextStyle(
                color: onBubbleColor,
                fontSize: theme.textTheme.bodyLarge?.fontSize ?? 16.0,
                height: theme.textTheme.bodyLarge?.height ?? 1.45,
              ),
            ),
          ),
        ],
      ],
    );
  }
}