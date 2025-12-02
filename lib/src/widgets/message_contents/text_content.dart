import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/utils/launcher_helper.dart';
import 'package:ai_chat/src/widgets/code_block.dart';
import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';

class TextContent extends StatelessWidget {
  final ChatMessage message;
  final Color onBubbleColor;

  const TextContent(
      {super.key, required this.message, required this.onBubbleColor});

  @override
  Widget build(BuildContext context) {
    final fontSize = Theme.of(context).textTheme.bodyLarge!.fontSize!;

    return Html(
      data: message.htmlContent ?? message.text,
      extensions: const [CodeBlockExtension()],
      style: {
        "body": Style(
          margin: Margins.zero,
          padding: HtmlPaddings.zero,
          color: onBubbleColor,
          fontSize: FontSize(fontSize),
          lineHeight: LineHeight.em(1.4),
        ),
        "*": Style(
          color: onBubbleColor,
          fontSize: FontSize(fontSize),
        ),
        "pre": Style(
          backgroundColor: Colors.black.withAlpha(51),
          padding: HtmlPaddings.all(12.0),
          fontFamily: 'monospace',
          margin: Margins.symmetric(vertical: 8.0),
          border: Border.all(color: Colors.transparent),
        ),
        "a": Style(
          color: Colors.lightBlueAccent,
          textDecoration: TextDecoration.underline,
        ),
        "ul": Style(
          margin: Margins.only(top: 5, bottom: 5),
          padding: HtmlPaddings.only(left: 20),
          display: Display.block,
        ),
        "ol": Style(
          margin: Margins.only(top: 5, bottom: 5),
          padding: HtmlPaddings.only(left: 20),
          display: Display.block,
        ),
        "li": Style(
          margin: Margins.only(bottom: 4),
        ),
        "hr": Style(
          margin: Margins.symmetric(vertical: 12, horizontal: 0),
          border: Border.all(color: Colors.transparent, width: 0),
          height: Height(0),
          display: Display.block,
        ),
      },
      onLinkTap: (url, _, __) {
        if (url != null) {
          launchUrlHelper(context, url);
        }
      },
    );
  }
}
