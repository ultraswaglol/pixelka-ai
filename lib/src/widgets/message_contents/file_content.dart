import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/agent/client_tool_registry.dart';
import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/utils/launcher_helper.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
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

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  IconData _resolveFileIcon(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.zip')) return Icons.folder_zip_outlined;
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
    final isLocalSaveable =
        !isRemoteUrl && _isAndroid && fileUrl != null && fileUrl.isNotEmpty;
    final promptText = message.text.trim();

    final fileIcon = _resolveFileIcon(fileName);

    void openOrSaveFile() async {
      final scaffoldMessenger = ScaffoldMessenger.of(context);
      if (isRemoteUrl) {
        // Внешний браузер корректно обрабатывает Content-Disposition: attachment на Android
        await launchUrlHelper(context, fileUrl);
        return;
      }
      if (isLocalSaveable) {
        final res = await ClientToolRegistry.saveLocalFileToDownloads(
          fileUrl,
          fileName: fileName,
        );
        if (!context.mounted) return;
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: Text(res.message),
            backgroundColor: res.ok ? Colors.green : theme.colorScheme.error,
          ),
        );
        return;
      }
      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: Text(l10n.errorLinkEmpty),
          backgroundColor: theme.colorScheme.error,
        ),
      );
    }

    final isActionable = isRemoteUrl || isLocalSaveable;

    final isDark = theme.brightness == Brightness.dark;
    final accentColor =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;

    final fileTile = ObsidianSurface(
      variant: ObsidianVariant.neutral,
      borderRadius: BorderRadius.circular(13),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      onTap: isActionable ? openOrSaveFile : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(fileIcon, size: 22, color: accentColor),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              fileName,
              style: TextStyle(
                color: onBubbleColor,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isActionable) ...[
            const SizedBox(width: 6),
            IconButton(
              icon: Icon(
                Icons.download_rounded,
                size: 20,
                color: accentColor,
              ),
              tooltip: isLocalSaveable ? 'Сохранить в Загрузки' : l10n.openFile,
              onPressed: openOrSaveFile,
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
        fileTile,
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