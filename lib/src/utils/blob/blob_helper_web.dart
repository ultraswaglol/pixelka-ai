import 'dart:typed_data';
import 'package:universal_html/html.dart' as html;

Future<String?> saveAudioBytes(Uint8List bytes) async {
  try {
    final blob = html.Blob([bytes], 'audio/aac');
    final url = html.Url.createObjectUrlFromBlob(blob);
    return url;
  } catch (e) {
    return null;
  }
}
