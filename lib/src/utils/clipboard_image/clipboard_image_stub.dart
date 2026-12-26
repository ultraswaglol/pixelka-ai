import 'dart:typed_data';

class PastedImage {
  final String path;
  final Uint8List bytes;
  const PastedImage({required this.path, required this.bytes});
}

Future<PastedImage?> readClipboardImage() async => null;