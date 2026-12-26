import 'dart:io';
import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

Future<void> saveImageToGallery(BuildContext context, String imageUrl) async {
  final l10n = AppLocalizations.of(context)!;
  final scaffoldMessenger = ScaffoldMessenger.of(context);

  bool granted = false;
  try {
    granted = await Gal.requestAccess(toAlbum: true);
  } catch (e) {
    debugPrint("Error requesting gallery access: $e");
    return;
  }

  if (!granted) {
    scaffoldMessenger.showSnackBar(SnackBar(
        content: Text(l10n.permissionNotGranted),
        backgroundColor: Colors.orangeAccent));
    return;
  }

  scaffoldMessenger
      .showSnackBar(SnackBar(content: Text(l10n.downloadingImage)));

  try {
    final response = await http.get(Uri.parse(imageUrl));
    if (response.statusCode == 200) {
      final Directory tempDir = await getTemporaryDirectory();
      final String tempPath = p.join(tempDir.path,
          'temp_image_${DateTime.now().millisecondsSinceEpoch}.jpg');
      final File tempFile = File(tempPath);
      await tempFile.writeAsBytes(response.bodyBytes);

      await Gal.putImage(tempPath, album: 'Pixelka Images');
      await tempFile.delete();

      if (context.mounted) {
        scaffoldMessenger.showSnackBar(SnackBar(
            content: Text(l10n.imageSavedToGallery),
            backgroundColor: Colors.green));
      }
    } else {
      if (context.mounted) {
        scaffoldMessenger
            .showSnackBar(SnackBar(content: Text(l10n.errorDownloading)));
      }
    }
  } catch (e) {
    debugPrint("Error: $e");
  }
}
