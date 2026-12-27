import 'dart:async';
import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class CodeBlock extends StatefulWidget {
  final String code;
  final String language;

  const CodeBlock({
    super.key,
    required this.code,
    this.language = '',
  });

  @override
  State<CodeBlock> createState() => _CodeBlockState();
}

class _CodeBlockState extends State<CodeBlock> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  void _copyCode() {
    final l10n = AppLocalizations.of(context)!;
    Clipboard.setData(ClipboardData(text: widget.code));

    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.codeCopied),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final headerColor =
        isDark ? const Color(0x08FFFFFF) : const Color(0xFFF1F2F8);
    final headerBorder =
        isDark ? const Color(0x14FFFFFF) : const Color(0x1418182A);
    final bodyBg = isDark ? Colors.transparent : const Color(0xFFFAFBFD);
    final label =
        widget.language.trim().isEmpty ? 'code' : widget.language.trim();

    return ObsidianSurface(
      variant: ObsidianVariant.neutral,
      borderRadius: BorderRadius.circular(14),
      margin: const EdgeInsets.symmetric(vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            decoration: BoxDecoration(
              color: headerColor,
              border: Border(bottom: BorderSide(color: headerBorder)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: _copyCode,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 14,
                          color: _copied
                              ? (isDark
                                  ? ObsidianColors.emeraldDark
                                  : ObsidianColors.emeraldLight)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _copied ? 'OK' : 'Copy',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: _copied
                                ? (isDark
                                    ? ObsidianColors.emeraldDark
                                    : ObsidianColors.emeraldLight)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          ColoredBox(
            color: bodyBg,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(12),
              child: Text.rich(
                TextSpan(
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    height: 1.5,
                    color: isDark
                        ? const Color(0xFFE2E8F0)
                        : const Color(0xFF1F2937),
                  ),
                  children: _highlightCode(widget.code, isDark),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final RegExp _syntaxRegex = RegExp(
  r'(?<comment>/\*[\s\S]*?\*/|//[^\n]*|#[^\n]*)'
  r'|(?<string>"""[\s\S]*?"""|'
  r"'''[\s\S]*?'''|"
  r'"(?:\\.|[^"\\\n])*"|'
  r"'(?:\\.|[^'\\\n])*'|"
  r'`(?:\\.|[^`\\])*`)'
  r'|(?<annotation>@[A-Za-z_][A-Za-z0-9_]*)'
  r'|(?<keyword>\b(?:abstract|as|assert|async|await|break|case|catch|class|const|continue|def|default|defer|del|do|elif|else|enum|except|export|extends|external|factory|false|final|finally|fn|for|from|func|function|get|go|if|implements|import|in|interface|is|lambda|late|let|match|mixin|mut|new|nil|None|nonlocal|not|null|on|operator|or|override|package|part|pass|private|protected|pub|public|raise|required|rethrow|return|sealed|select|self|set|static|struct|super|switch|sync|this|throw|true|True|False|try|type|typedef|typeof|var|void|while|with|yield)\b)'
  r'|(?<number>\b0x[0-9a-fA-F]+\b|\b\d+(?:\.\d+)?\b)'
  r'|(?<type>\b[A-Z][A-Za-z0-9_]*\b)',
  multiLine: true,
);

List<TextSpan> _highlightCode(String code, bool isDark) {
  final commentColor =
      isDark ? const Color(0xFF6B7280) : const Color(0xFF6B7280);
  final stringColor =
      isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D);
  final keywordColor =
      isDark ? const Color(0xFFC084FC) : const Color(0xFF7C3AED);
  final numberColor =
      isDark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C);
  final typeColor = isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1);
  final annotationColor =
      isDark ? const Color(0xFFFDE047) : const Color(0xFFA16207);

  final spans = <TextSpan>[];
  int lastEnd = 0;

  for (final match in _syntaxRegex.allMatches(code)) {
    if (match.start > lastEnd) {
      spans.add(TextSpan(text: code.substring(lastEnd, match.start)));
    }

    final token = match.group(0)!;
    TextStyle? style;

    if (match.namedGroup('comment') != null) {
      style = TextStyle(color: commentColor, fontStyle: FontStyle.italic);
    } else if (match.namedGroup('string') != null) {
      style = TextStyle(color: stringColor);
    } else if (match.namedGroup('annotation') != null) {
      style = TextStyle(color: annotationColor);
    } else if (match.namedGroup('keyword') != null) {
      style = TextStyle(color: keywordColor, fontWeight: FontWeight.w600);
    } else if (match.namedGroup('number') != null) {
      style = TextStyle(color: numberColor);
    } else if (match.namedGroup('type') != null) {
      style = TextStyle(color: typeColor);
    }

    spans.add(TextSpan(text: token, style: style));
    lastEnd = match.end;
  }

  if (lastEnd < code.length) {
    spans.add(TextSpan(text: code.substring(lastEnd)));
  }

  return spans;
}