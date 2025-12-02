import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

Future<String?> saveAudioBytes(Uint8List bytes) async {
  try {
    final appDir = await getApplicationDocumentsDirectory();
    final fileName = 'audio_${DateTime.now().millisecondsSinceEpoch}.aac';
    final path = p.join(appDir.path, fileName);

    final file = File(path);
    await file.writeAsBytes(bytes);

    return path;
  } catch (e) {
    return null;
  }
}
