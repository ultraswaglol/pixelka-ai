import 'package:material_ui/material_ui.dart';

Widget buildLocalImage(
  String path, {
  BoxFit fit = BoxFit.cover,
  Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
}) {
  return Image.network(
    path,
    fit: fit,
    errorBuilder: errorBuilder,
  );
}