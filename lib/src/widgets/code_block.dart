import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_html/flutter_html.dart';

class CodeBlock extends StatelessWidget {
  final String text;

  const CodeBlock({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(51),
        borderRadius: BorderRadius.circular(8),
      ),
      margin: const EdgeInsets.symmetric(vertical: 8.0),
      child: Stack(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding:
                const EdgeInsets.only(left: 16, right: 48, top: 12, bottom: 12),
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'monospace',
                color: theme.colorScheme.onSurface,
                fontSize: 14,
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              icon: Icon(Icons.copy,
                  size: 16, color: theme.colorScheme.onSurface.withAlpha(179)),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: text));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Copied to clipboard!'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class CodeBlockExtension extends HtmlExtension {
  const CodeBlockExtension();

  @override
  Set<String> get supportedTags => {'pre'};

  @override
  InlineSpan build(ExtensionContext context) {
    final text = context.element?.text ?? '';
    return WidgetSpan(child: CodeBlock(text: text.trim()));
  }
}
