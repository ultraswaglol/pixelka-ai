import 'dart:io';
import 'dart:typed_data';

class PastedImage {
  final String path;
  final Uint8List bytes;
  const PastedImage({required this.path, required this.bytes});
}

Future<PastedImage?> readClipboardImage() async {
  if (!Platform.isLinux) return null;

  Uint8List? bytes;

  // Wayland (KDE Plasma / GNOME)
  bytes = await _tryReadBytes('wl-paste', ['--type', 'image/png']);
  // Фолбэк для X11
  bytes ??= await _tryReadBytes(
    'xclip',
    ['-selection', 'clipboard', '-t', 'image/png', '-o'],
  );

  if (bytes == null || bytes.isEmpty) return null;

  final file = File(
    '${Directory.systemTemp.path}/pixelka_paste_${DateTime.now().millisecondsSinceEpoch}.png',
  );
  await file.writeAsBytes(bytes, flush: true);
  return PastedImage(path: file.path, bytes: bytes);
}

Future<Uint8List?> _tryReadBytes(String executable, List<String> args) async {
  try {
    final result = await Process.run(
      executable,
      args,
      stdoutEncoding: null,
    );
    if (result.exitCode == 0 && result.stdout is List<int>) {
      final data = Uint8List.fromList(result.stdout as List<int>);
      if (data.isNotEmpty) return data;
    }
  } catch (_) {}
  return null;
}