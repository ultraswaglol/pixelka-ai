import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/pages/web_view_page.dart';
import 'package:flutter/material.dart';

class FileContent extends StatelessWidget {
  final ChatMessage message;
  final Color onBubbleColor;

  const FileContent(
      {super.key, required this.message, required this.onBubbleColor});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final fileName = message.fileName ?? l10n.unnamedFile;
    final fileUrl = message.fileUrl;

    IconData fileIcon = Icons.insert_drive_file_outlined;
    if (fileName.toLowerCase().endsWith('.pdf')) {
      fileIcon = Icons.picture_as_pdf_outlined;
    } else if (fileName.toLowerCase().endsWith('.xlsx') ||
        fileName.toLowerCase().endsWith('.xls')) {
      fileIcon = Icons.table_chart_outlined;
    } else if (fileName.toLowerCase().endsWith('.docx') ||
        fileName.toLowerCase().endsWith('.doc')) {
      fileIcon = Icons.description_outlined;
    }

    void openFileInWebView() {
      final scaffoldMessenger = ScaffoldMessenger.of(context);
      if (fileUrl != null && fileUrl.isNotEmpty) {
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
        scaffoldMessenger.showSnackBar(
          SnackBar(
              content: Text(l10n.errorLinkEmpty),
              backgroundColor: theme.colorScheme.error),
        );
      }
    }

    return ListTile(
      leading: Icon(fileIcon, color: onBubbleColor.withAlpha(178)),
      title: Text(
        fileName,
        style: TextStyle(color: onBubbleColor),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        icon:
            Icon(Icons.open_in_new_outlined, color: theme.colorScheme.primary),
        tooltip: l10n.openFile,
        onPressed: fileUrl != null ? openFileInWebView : null,
      ),
      onTap: fileUrl != null ? openFileInWebView : null,
      dense: true,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
    );
  }
}
