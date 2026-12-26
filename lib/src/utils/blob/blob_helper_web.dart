import 'dart:typed_data';
import 'package:universal_html/html.dart' as html;

Future<String?> saveAudioBytes(Uint8List bytes) async {
  try {
    final blob = html.Blob([bytes], 'audio/mpeg');
    final url = html.Url.createObjectUrlFromBlob(blob);
    return url;
  } catch (e) {
    return null;
  }
}

Future<String?> saveImageFile(String sourcePath, {Uint8List? bytes}) async {
  return sourcePath;
}

Future<String?> savePickedFile(
  String? sourcePath,
  String fileName, {
  Uint8List? bytes,
}) async {
  return sourcePath;
}

Future<void> deleteLocalFile(String path) async {
  try {
    if (path.startsWith('blob:')) {
      html.Url.revokeObjectUrl(path);
    }
  } catch (_) {}
}