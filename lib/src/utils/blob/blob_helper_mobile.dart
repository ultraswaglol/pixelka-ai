import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<String?> saveAudioBytes(Uint8List bytes) async {
  try {
    final appDir = await getApplicationDocumentsDirectory();
    final fileName = 'audio_${DateTime.now().millisecondsSinceEpoch}.mp3';
    final path = p.join(appDir.path, fileName);

    final file = File(path);
    await file.writeAsBytes(bytes, flush: true);

    return path;
  } catch (e) {
    debugPrint('Error saving audio bytes: $e');
    return null;
  }
}

Future<String?> saveImageFile(String sourcePath, {Uint8List? bytes}) async {
  try {
    final appDir = await getApplicationDocumentsDirectory();
    final imagesDir = Directory(p.join(appDir.path, 'images'));
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }

    // Если файл уже лежит в нашей постоянной папке — не дублируем
    if (p.isWithin(imagesDir.path, sourcePath) && await File(sourcePath).exists()) {
      return sourcePath;
    }

    var ext = p.extension(sourcePath).toLowerCase();
    if (ext.isEmpty || ext.length > 5) {
      ext = '.jpg';
    }

    final fileName = 'img_${DateTime.now().millisecondsSinceEpoch}$ext';
    final targetPath = p.join(imagesDir.path, fileName);

    final sourceFile = File(sourcePath);
    if (await sourceFile.exists()) {
      await sourceFile.copy(targetPath);
      return targetPath;
    }

    if (bytes != null && bytes.isNotEmpty) {
      await File(targetPath).writeAsBytes(bytes, flush: true);
      return targetPath;
    }

    return null;
  } catch (e) {
    debugPrint('Error saving image locally: $e');
    return null;
  }
}

Future<String?> savePickedFile(
  String? sourcePath,
  String fileName, {
  Uint8List? bytes,
}) async {
  try {
    final appDir = await getApplicationDocumentsDirectory();
    final filesDir = Directory(p.join(appDir.path, 'files'));
    if (!await filesDir.exists()) {
      await filesDir.create(recursive: true);
    }

    if (sourcePath != null &&
        sourcePath.isNotEmpty &&
        !sourcePath.startsWith('content://') &&
        p.isWithin(filesDir.path, sourcePath) &&
        await File(sourcePath).exists()) {
      return sourcePath;
    }

    final rawName = p.basename(fileName.trim().isNotEmpty ? fileName : 'file');
    final safeName = rawName.replaceAll(RegExp(r'[^A-Za-zА-Яа-яЁё0-9._-]'), '_');
    final targetPath = p.join(
      filesDir.path,
      '${DateTime.now().millisecondsSinceEpoch}_$safeName',
    );

    if (sourcePath != null &&
        sourcePath.isNotEmpty &&
        !sourcePath.startsWith('content://')) {
      final src = File(sourcePath);
      if (await src.exists()) {
        await src.copy(targetPath);
        return targetPath;
      }
    }

    if (bytes != null && bytes.isNotEmpty) {
      await File(targetPath).writeAsBytes(bytes, flush: true);
      return targetPath;
    }

    return null;
  } catch (e) {
    debugPrint('Error saving picked file locally: $e');
    return null;
  }
}

Future<void> deleteLocalFile(String path) async {
  try {
    if (path.isEmpty) return;
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (e) {
    debugPrint('Error deleting local file $path: $e');
  }
}