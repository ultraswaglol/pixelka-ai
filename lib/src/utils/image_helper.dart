import 'dart:io';
import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:universal_html/html.dart' as html;

Future<void> downloadAndSaveImage(
    BuildContext context, String? imageUrl) async {
  final l10n = AppLocalizations.of(context)!;
  final theme = Theme.of(context);
  final scaffoldMessenger = ScaffoldMessenger.of(context);

  if (imageUrl == null || imageUrl.isEmpty) {
    scaffoldMessenger.showSnackBar(
      SnackBar(
          content: Text(l10n.errorImageURLMissing),
          backgroundColor: theme.colorScheme.error),
    );
    return;
  }

  if (kIsWeb) {
    try {
      scaffoldMessenger.showSnackBar(
        SnackBar(content: Text(l10n.downloadingImage)),
      );
      final anchor = html.AnchorElement(href: imageUrl)
        ..target = 'blank'
        ..download =
            'pixelka_image_${DateTime.now().millisecondsSinceEpoch}.jpg';

      html.document.body?.children.add(anchor);
      anchor.click();
      html.document.body?.children.remove(anchor);

      return;
    } catch (e) {
      debugPrint("Web download error: $e");
      scaffoldMessenger.showSnackBar(
        SnackBar(
            content: Text('${l10n.errorDownloading}: $e'),
            backgroundColor: theme.colorScheme.error),
      );
      return;
    }
  }
  bool granted = false;
  try {
    granted = await Gal.requestAccess(toAlbum: true);
  } catch (e) {
    debugPrint("Error requesting gallery access: $e");
    if (context.mounted) {
      scaffoldMessenger.showSnackBar(
        SnackBar(
            content: Text('${l10n.errorRequestAccessGallery}: $e'),
            backgroundColor: theme.colorScheme.error),
      );
    }
    return;
  }

  if (!context.mounted) return;

  if (!granted) {
    scaffoldMessenger.showSnackBar(
      SnackBar(
          content: Text(l10n.permissionNotGranted),
          backgroundColor: Colors.orangeAccent),
    );
    return;
  }

  scaffoldMessenger.showSnackBar(
    SnackBar(content: Text(l10n.downloadingImage)),
  );

  try {
    final response = await http.get(Uri.parse(imageUrl));
    if (!context.mounted) return;

    if (response.statusCode == 200) {
      final Directory tempDir = await getTemporaryDirectory();
      final String tempPath = p.join(tempDir.path,
          'temp_image_${DateTime.now().millisecondsSinceEpoch}.jpg');
      final File tempFile = File(tempPath);
      await tempFile.writeAsBytes(response.bodyBytes);

      await Gal.putImage(tempPath, album: 'Pixelka Images');
      await tempFile.delete();

      if (!context.mounted) return;
      scaffoldMessenger.showSnackBar(
        SnackBar(
            content: Text(l10n.imageSavedToGallery),
            backgroundColor: Colors.green),
      );
    } else {
      scaffoldMessenger.showSnackBar(
        SnackBar(
            content: Text('${l10n.errorDownloading}: ${response.statusCode}'),
            backgroundColor: theme.colorScheme.error),
      );
    }
  } catch (e) {
    debugPrint("Error downloading/saving image: $e");
    if (!context.mounted) return;
    scaffoldMessenger.showSnackBar(
      SnackBar(
          content: Text('${l10n.errorSaving}: $e'),
          backgroundColor: theme.colorScheme.error),
    );
  }
}
