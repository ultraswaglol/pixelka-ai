import 'dart:io';
import 'package:material_ui/material_ui.dart';

Widget buildLocalImage(
  String path, {
  BoxFit fit = BoxFit.cover,
  Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
}) {
  return Image.file(
    File(path),
    fit: fit,
    errorBuilder: errorBuilder,
  );
}