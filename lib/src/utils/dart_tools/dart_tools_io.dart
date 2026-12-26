import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class DartToolResult {
  final bool ok;
  final String message;
  final String? output;
  final String? resultPath;
  final String? resultType; // 'image' | 'file'

  const DartToolResult({
    required this.ok,
    required this.message,
    this.output,
    this.resultPath,
    this.resultType,
  });
}

const int _maxArchiveEntries = 500;
const int _maxExtractBytes = 100 * 1024 * 1024; // 100 MB
const int _maxScanEntries = 2500;

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes Б';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} КБ';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} ГБ';
}

Future<Directory> _getOutputDir() async {
  final appDir = await getApplicationDocumentsDirectory();
  final outDir = Directory(p.join(appDir.path, 'pixelka_out'));
  if (!await outDir.exists()) {
    await outDir.create(recursive: true);
  }
  return outDir;
}

Future<Directory?> _resolveFolder(String rawFolder) async {
  final key = rawFolder.trim().toLowerCase();
  if (key.isEmpty || key == 'downloads' || key == 'загрузки') {
    if (Platform.isAndroid) {
      for (final candidate in [
        '/storage/emulated/0/Download',
        '/sdcard/Download',
      ]) {
        final d = Directory(candidate);
        if (await d.exists()) return d;
      }
      return await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
    }
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null) {
      for (final name in ['Downloads', 'Загрузки']) {
        final d = Directory(p.join(home, name));
        if (await d.exists()) return d;
      }
    }
    return await getDownloadsDirectory() ??
        await getApplicationDocumentsDirectory();
  }

  if (key == 'documents' || key == 'документы') {
    if (Platform.isAndroid) {
      final d = Directory('/storage/emulated/0/Documents');
      if (await d.exists()) return d;
      return await getApplicationDocumentsDirectory();
    }
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null) {
      for (final name in ['Documents', 'Документы']) {
        final d = Directory(p.join(home, name));
        if (await d.exists()) return d;
      }
    }
    return await getApplicationDocumentsDirectory();
  }

  if (key == 'pictures' || key == 'images' || key == 'изображения') {
    if (Platform.isAndroid) {
      for (final candidate in [
        '/storage/emulated/0/Pictures',
        '/storage/emulated/0/DCIM',
      ]) {
        final d = Directory(candidate);
        if (await d.exists()) return d;
      }
    }
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null) {
      for (final name in ['Pictures', 'Изображения']) {
        final d = Directory(p.join(home, name));
        if (await d.exists()) return d;
      }
    }
    return await getApplicationDocumentsDirectory();
  }

  if (key == 'desktop' || key == 'рабочий стол') {
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null) {
      for (final name in ['Desktop', 'Рабочий стол']) {
        final d = Directory(p.join(home, name));
        if (await d.exists()) return d;
      }
    }
    return await getApplicationDocumentsDirectory();
  }

  if (key == 'outputs' || key == 'app_outputs' || key == 'pixelka') {
    return await _getOutputDir();
  }

  final expanded = rawFolder.startsWith('~/')
      ? p.join(Platform.environment['HOME'] ?? '', rawFolder.substring(2))
      : rawFolder.trim();
  final custom = Directory(expanded);
  if (await custom.exists()) return custom;
  return null;
}

Future<DartToolResult> manageLocalFiles({
  required String mode,
  String folder = 'downloads',
  String query = '',
  int limit = 10,
}) async {
  final dir = await _resolveFolder(folder);
  if (dir == null) {
    return DartToolResult(
      ok: false,
      message: 'Папка «$folder» не найдена или недоступна',
    );
  }

  final normMode = mode.trim().toLowerCase();
  final cleanQuery = query.trim().toLowerCase();
  final maxItems = limit.clamp(1, 30);

  final entries = <({String name, String path, int size, DateTime modified, bool isDir})>[];
  int scanned = 0;
  int skippedDirs = 0;
  bool hitLimit = false;
  bool rootAccessDenied = false;
  String? rootErrorMsg;

  final recursive = normMode == 'find_large' || normMode == 'search';
  final queue = <Directory>[dir];

  while (queue.isNotEmpty && !hitLimit) {
    final currentDir = queue.removeAt(0);
    final isRoot = currentDir.path == dir.path;
    try {
      await for (final entity in currentDir.list(recursive: false, followLinks: false)) {
        scanned++;
        if (scanned > _maxScanEntries) {
          hitLimit = true;
          break;
        }
        final name = p.basename(entity.path);
        if (name.startsWith('.')) continue;

        if (entity is File) {
          if (normMode == 'search' && cleanQuery.isNotEmpty) {
            if (!name.toLowerCase().contains(cleanQuery)) continue;
          }
          try {
            final stat = await entity.stat();
            entries.add((
              name: name,
              path: entity.path,
              size: stat.size,
              modified: stat.modified,
              isDir: false,
            ));
          } catch (_) {}
        } else if (entity is Directory) {
          if (recursive) {
            queue.add(entity);
          } else if (normMode == 'list') {
            try {
              final stat = await entity.stat();
              entries.add((
                name: '$name/',
                path: entity.path,
                size: 0,
                modified: stat.modified,
                isDir: true,
              ));
            } catch (_) {}
          }
        }
      }
    } on FileSystemException catch (e) {
      if (isRoot) {
        rootAccessDenied = true;
        rootErrorMsg = e.message;
        break;
      } else {
        skippedDirs++;
      }
    }
  }

  if (rootAccessDenied) {
    final androidHint = Platform.isAndroid
        ? ' На Android 11+ доступ к общим системным папкам ограничен Scoped Storage (папка «outputs» приложения доступна всегда).'
        : '';
    return DartToolResult(
      ok: false,
      message: 'Нет доступа к папке «${dir.path}»: ${rootErrorMsg ?? 'отказано'}.$androidHint',
    );
  }

  if (normMode == 'find_large') {
    entries.sort((a, b) => b.size.compareTo(a.size));
  } else {
    entries.sort((a, b) => b.modified.compareTo(a.modified));
  }

  final shown = entries.take(maxItems).toList();
  if (shown.isEmpty) {
    final androidNote = Platform.isAndroid &&
            !p.isWithin((await getApplicationDocumentsDirectory()).path, dir.path)
        ? '\nПримечание: на Android 11+ приложение видит в общих папках только свои файлы (Scoped Storage). Проверьте папку «outputs» или прикрепите файл в чат.'
        : '';
    return DartToolResult(
      ok: true,
      message: 'Файлы не найдены (${p.basename(dir.path)})',
      output: 'Папка: ${dir.path}\nПодходящих файлов не найдено.$androidNote',
    );
  }

  final lines = <String>['Папка: ${dir.path}'];
  for (final e in shown) {
    final date =
        '${e.modified.day.toString().padLeft(2, '0')}.${e.modified.month.toString().padLeft(2, '0')}.${e.modified.year}';
    if (e.isDir) {
      lines.add('[папка] ${e.name}  ($date)');
    } else {
      final rel = p.relative(e.path, from: dir.path);
      lines.add('${_formatBytes(e.size).padRight(9)} $rel  ($date)');
    }
  }
  if (entries.length > shown.length) {
    lines.add('... показано ${shown.length} из ${entries.length}');
  }
  if (skippedDirs > 0) {
    lines.add('(пропущено защищённых подпапок: $skippedDirs)');
  }
  if (hitLimit) {
    lines.add('(просканированы первые $_maxScanEntries объектов)');
  }

  return DartToolResult(
    ok: true,
    message: 'Найдено объектов: ${shown.length}',
    output: lines.join('\n'),
  );
}

Future<DartToolResult> processLocalImage({
  required String sourcePath,
  int? maxWidth,
  int quality = 80,
  String format = 'jpg',
  bool grayscale = false,
  int rotate = 0,
}) async {
  final cleanPath = sourcePath.trim();
  if (cleanPath.isEmpty) {
    return const DartToolResult(
      ok: false,
      message: 'Не указано изображение. Сначала прикрепите картинку в чат.',
    );
  }

  final srcFile = File(cleanPath);
  if (!await srcFile.exists()) {
    return DartToolResult(
      ok: false,
      message: 'Файл изображения не найден: ${p.basename(cleanPath)}',
    );
  }

  final origBytes = await srcFile.readAsBytes();
  final origSize = origBytes.length;
  final normFormat = format.trim().toLowerCase() == 'png' ? 'png' : 'jpg';
  final clampedQuality = quality.clamp(10, 95);
  final normRotate = ((rotate % 360) + 360) % 360;

  try {
    final processed = await Isolate.run(() {
      final decoded = img.decodeImage(origBytes);
      if (decoded == null) return null;

      var current = img.bakeOrientation(decoded);
      final origW = current.width;
      final origH = current.height;

      if (normRotate == 90 || normRotate == 180 || normRotate == 270) {
        current = img.copyRotate(current, angle: normRotate);
      }
      if (maxWidth != null && maxWidth > 0 && current.width > maxWidth) {
        current = img.copyResize(current, width: maxWidth);
      }
      if (grayscale) {
        current = img.grayscale(current);
      }

      final Uint8List outBytes = normFormat == 'png'
          ? Uint8List.fromList(img.encodePng(current))
          : Uint8List.fromList(img.encodeJpg(current, quality: clampedQuality));

      return (
        bytes: outBytes,
        origW: origW,
        origH: origH,
        newW: current.width,
        newH: current.height,
      );
    });

    if (processed == null) {
      return const DartToolResult(
        ok: false,
        message: 'Не удалось прочитать формат изображения (поддерживаются JPG, PNG, WebP, BMP, GIF).',
      );
    }

    final outDir = await _getOutputDir();
    final stem = p.basenameWithoutExtension(cleanPath);
    final outName =
        '${stem}_${DateTime.now().millisecondsSinceEpoch}.$normFormat';
    final outPath = p.join(outDir.path, outName);
    await File(outPath).writeAsBytes(processed.bytes, flush: true);

    final newSize = processed.bytes.length;
    final savedPct = origSize > 0
        ? (((origSize - newSize) / origSize) * 100).round()
        : 0;
    final deltaText = savedPct >= 0 ? 'уменьшен на $savedPct%' : 'изменён (${savedPct.abs()}% больше)';

    final summary = [
      'Файл: $outName',
      'Путь: $outPath',
      'Разрешение: ${processed.origW}×${processed.origH} → ${processed.newW}×${processed.newH}',
      'Размер: ${_formatBytes(origSize)} → ${_formatBytes(newSize)} ($deltaText)',
    ].join('\n');

    return DartToolResult(
      ok: true,
      message: '${processed.newW}×${processed.newH} · ${_formatBytes(newSize)}',
      output: summary,
      resultPath: outPath,
      resultType: 'image',
    );
  } catch (e) {
    return DartToolResult(
      ok: false,
      message: 'Ошибка обработки изображения: $e',
    );
  }
}

Future<DartToolResult> manageLocalArchive({
  required String mode,
  required String sourcePath,
  String? outputName,
}) async {
  final cleanPath = sourcePath.trim();
  if (cleanPath.isEmpty) {
    return const DartToolResult(
      ok: false,
      message: 'Не указан файл или архив. Сначала прикрепите файл в чат.',
    );
  }

  final normMode = mode.trim().toLowerCase();

  try {
    if (normMode == 'list') {
      final file = File(cleanPath);
      if (!await file.exists()) {
        return DartToolResult(
          ok: false,
          message: 'Архив не найден: ${p.basename(cleanPath)}',
        );
      }
      final bytes = await file.readAsBytes();
      final lines = await Isolate.run(() {
        final archive = ZipDecoder().decodeBytes(bytes);
        final out = <String>['Файлов в архиве: ${archive.length}'];
        for (final entry in archive.take(50)) {
          if (entry.isFile) {
            out.add('${_formatBytes(entry.size).padRight(9)} ${entry.name}');
          } else {
            out.add('[папка]   ${entry.name}');
          }
        }
        if (archive.length > 50) {
          out.add('... и ещё ${archive.length - 50} элементов');
        }
        return out;
      });
      return DartToolResult(
        ok: true,
        message: 'Содержимое архива получено',
        output: lines.join('\n'),
      );
    }

    if (normMode == 'extract') {
      final file = File(cleanPath);
      if (!await file.exists()) {
        return DartToolResult(
          ok: false,
          message: 'Архив не найден: ${p.basename(cleanPath)}',
        );
      }
      final outBase = await _getOutputDir();
      final stem = p.basenameWithoutExtension(cleanPath);
      final targetDir = Directory(
        p.join(outBase.path, '${stem}_${DateTime.now().millisecondsSinceEpoch}'),
      );
      await targetDir.create(recursive: true);

      final bytes = await file.readAsBytes();
      final targetPathBase = targetDir.path;

      final extractInfo = await Isolate.run(() {
        final archive = ZipDecoder().decodeBytes(bytes);
        int count = 0;
        int totalBytes = 0;
        final names = <String>[];

        for (final entry in archive) {
          if (count >= _maxArchiveEntries) break;
          if (!entry.isFile) continue;

          // Защита от Zip Slip (выхода за пределы папки распаковки через ../)
          final normalized = p.normalize(p.join(targetPathBase, entry.name));
          if (!p.isWithin(targetPathBase, normalized)) {
            continue;
          }

          final content = entry.readBytes();
          if (content == null) continue;
          totalBytes += content.length;
          if (totalBytes > _maxExtractBytes) {
            break;
          }

          final outFile = File(normalized);
          outFile.createSync(recursive: true);
          outFile.writeAsBytesSync(content, flush: true);
          count++;
          if (names.length < 30) {
            names.add(entry.name);
          }
        }
        return (count: count, totalBytes: totalBytes, names: names);
      });

      final lines = <String>[
        'Распаковано файлов: ${extractInfo.count} (${_formatBytes(extractInfo.totalBytes)})',
        'Папка: ${targetDir.path}',
        ...extractInfo.names.map((n) => '• $n'),
      ];
      if (extractInfo.count > extractInfo.names.length) {
        lines.add('... и ещё ${extractInfo.count - extractInfo.names.length}');
      }

      return DartToolResult(
        ok: true,
        message: 'Распаковано файлов: ${extractInfo.count}',
        output: lines.join('\n'),
        resultPath: targetDir.path,
        resultType: 'file',
      );
    }

    if (normMode == 'create') {
      final isFile = await FileSystemEntity.isFile(cleanPath);
      final isDir = await FileSystemEntity.isDirectory(cleanPath);
      if (!isFile && !isDir) {
        return DartToolResult(
          ok: false,
          message: 'Файл или папка не найдены: $cleanPath',
        );
      }

      final outBase = await _getOutputDir();
      final baseName = (outputName != null && outputName.trim().isNotEmpty)
          ? p.basenameWithoutExtension(outputName.trim())
          : p.basenameWithoutExtension(cleanPath);
      final zipName = '${baseName}_${DateTime.now().millisecondsSinceEpoch}.zip';
      final zipPath = p.join(outBase.path, zipName);

      final zipInfo = await Isolate.run(() {
        final archive = Archive();
        int count = 0;

        if (isFile) {
          final f = File(cleanPath);
          final data = f.readAsBytesSync();
          archive.addFile(ArchiveFile(p.basename(cleanPath), data.length, data));
          count = 1;
        } else {
          final rootDir = Directory(cleanPath);
          for (final entity in rootDir.listSync(recursive: true, followLinks: false)) {
            if (count >= _maxArchiveEntries) break;
            if (entity is File) {
              final rel = p.relative(entity.path, from: rootDir.path);
              final data = entity.readAsBytesSync();
              archive.addFile(ArchiveFile(rel, data.length, data));
              count++;
            }
          }
        }

        final encoded = ZipEncoder().encode(archive);
        File(zipPath).writeAsBytesSync(encoded, flush: true);
        return (count: count, size: encoded.length);
      });

      return DartToolResult(
        ok: true,
        message: 'Архив создан (${_formatBytes(zipInfo.size)})',
        output: 'Архив: $zipName\nПуть: $zipPath\nФайлов: ${zipInfo.count}\nРазмер: ${_formatBytes(zipInfo.size)}',
        resultPath: zipPath,
        resultType: 'file',
      );
    }

    return DartToolResult(
      ok: false,
      message: 'Неизвестный режим архива: $mode (ожидается list, extract или create)',
    );
  } catch (e) {
    return DartToolResult(
      ok: false,
      message: 'Ошибка работы с архивом: $e',
    );
  }
}