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

Future<DartToolResult> manageLocalFiles({
  required String mode,
  String folder = 'downloads',
  String query = '',
  int limit = 10,
}) async {
  return const DartToolResult(
    ok: false,
    message: 'Работа с локальными файлами недоступна в браузере',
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
  return const DartToolResult(
    ok: false,
    message: 'Обработка изображений недоступна в браузере',
  );
}

Future<DartToolResult> manageLocalArchive({
  required String mode,
  required String sourcePath,
  String? outputName,
}) async {
  return const DartToolResult(
    ok: false,
    message: 'Работа с ZIP-архивами недоступна в браузере',
  );
}