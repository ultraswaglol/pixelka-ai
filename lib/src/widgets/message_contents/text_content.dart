import 'dart:convert';

import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/agent/action_confirmation_card.dart';
import 'package:ai_chat/src/models/agent_event.dart';
import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/providers/chat_message_service.dart';
import 'package:ai_chat/src/utils/launcher_helper.dart';
import 'package:ai_chat/src/widgets/code_block.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

Duration? extractGenerationDuration(String raw) {
  final match = RegExp(r'^<gen_ms>(\d+)</gen_ms>').firstMatch(raw);
  if (match == null) return null;
  final ms = int.tryParse(match.group(1)!);
  if (ms == null || ms <= 0) return null;
  return Duration(milliseconds: ms);
}

String formatGenerationDuration(Duration d) {
  if (d.inSeconds < 60) {
    return '${(d.inMilliseconds / 1000).toStringAsFixed(1)} с';
  }
  final mins = d.inMinutes;
  final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minsм $secsс';
}

String stripThinkingTag(String raw) {
  var result = raw.replaceFirst(RegExp(r'^<gen_ms>\d+</gen_ms>\s*'), '');
  result = result.replaceFirst(RegExp(r'^<turns>\d+</turns>\s*'), '');

  final closedThinkRegex = RegExp(r'^<think>[\s\S]*?</think>\s*');
  if (closedThinkRegex.hasMatch(result)) {
    result = result.replaceFirst(closedThinkRegex, '').trimLeft();
  } else if (result.startsWith('<think>')) {
    return '';
  }

  final stepsRegex = RegExp(r'^<agent_steps>[\s\S]*?</agent_steps>\s*');
  if (stepsRegex.hasMatch(result)) {
    result = result.replaceFirst(stepsRegex, '').trimLeft();
  }

  final actionsRegex = RegExp(r'^<client_actions>[\s\S]*?</client_actions>\s*');
  if (actionsRegex.hasMatch(result)) {
    result = result.replaceFirst(actionsRegex, '').trimLeft();
  }
  return result;
}

String _replaceClientActionInRaw(String rawText, ClientActionItem updated) {
  final regex = RegExp(r'<client_actions>([\s\S]*?)</client_actions>');
  final match = regex.firstMatch(rawText);
  if (match == null) return rawText;

  try {
    final decoded = json.decode(match.group(1)!);
    if (decoded is! List) return rawText;
    final list = decoded.map((item) {
      if (item is Map && item['id']?.toString() == updated.id) {
        return updated.toJson();
      }
      return item;
    }).toList();
    return rawText.replaceRange(
      match.start,
      match.end,
      '<client_actions>${json.encode(list)}</client_actions>',
    );
  } catch (_) {
    return rawText;
  }
}

class _AgentStepItem {
  final String id;
  final String name;
  final String label;
  final String summary;
  final String status;

  const _AgentStepItem({
    required this.id,
    required this.name,
    required this.label,
    required this.summary,
    required this.status,
  });
}

md.ExtensionSet _buildMarkdownExtensionSet() {
  return md.ExtensionSet(
    [
      const _LatexBlockSyntax(),
      ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
    ],
    [
      _LatexInlineSyntax(),
      ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
    ],
  );
}

class TextContent extends StatelessWidget {
  final ChatMessage message;
  final Color onBubbleColor;

  const TextContent({
    super.key,
    required this.message,
    required this.onBubbleColor,
  });

  ({
    String? thinking,
    bool isThinkingNow,
    List<_AgentStepItem> steps,
    List<ClientActionItem> actions,
    String answer,
  }) _parseMessage(String raw) {
    String? thinking;
    bool isThinkingNow = false;
    var rest = raw.replaceFirst(RegExp(r'^<gen_ms>\d+</gen_ms>\s*'), '');
    rest = rest.replaceFirst(RegExp(r'^<turns>\d+</turns>\s*'), '');

    if (rest.startsWith('<think>')) {
      final closeIdx = rest.indexOf('</think>');
      if (closeIdx == -1) {
        return (
          thinking: rest.substring('<think>'.length).trim(),
          isThinkingNow: true,
          steps: const [],
          actions: const [],
          answer: '',
        );
      }
      thinking = rest.substring('<think>'.length, closeIdx).trim();
      rest = rest.substring(closeIdx + '</think>'.length).trimLeft();
    }

    final steps = <_AgentStepItem>[];
    if (rest.startsWith('<agent_steps>')) {
      final closeIdx = rest.indexOf('</agent_steps>');
      if (closeIdx != -1) {
        final jsonStr = rest.substring('<agent_steps>'.length, closeIdx);
        try {
          final decoded = json.decode(jsonStr);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map) {
                steps.add(
                  _AgentStepItem(
                    id: item['id']?.toString() ?? '',
                    name: item['name']?.toString() ?? '',
                    label: item['label']?.toString() ?? 'Действие',
                    summary: item['summary']?.toString() ?? '',
                    status: item['status']?.toString() ?? 'done',
                  ),
                );
              }
            }
          }
        } catch (_) {}
        rest = rest.substring(closeIdx + '</agent_steps>'.length).trimLeft();
      }
    }

    final actions = <ClientActionItem>[];
    if (rest.startsWith('<client_actions>')) {
      final closeIdx = rest.indexOf('</client_actions>');
      if (closeIdx != -1) {
        final jsonStr = rest.substring('<client_actions>'.length, closeIdx);
        try {
          final decoded = json.decode(jsonStr);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map) {
                actions.add(
                  ClientActionItem.fromJson(Map<String, dynamic>.from(item)),
                );
              }
            }
          }
        } catch (_) {}
        rest = rest.substring(closeIdx + '</client_actions>'.length).trimLeft();
      }
    }

    return (
      thinking: thinking,
      isThinkingNow: isThinkingNow,
      steps: steps,
      actions: actions,
      answer: rest,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final isDark = theme.brightness == Brightness.dark;
    final baseFontSize = theme.textTheme.bodyLarge?.fontSize ?? 16.0;
    final baseHeight = theme.textTheme.bodyLarge?.height ?? 1.45;

    final parsed = _parseMessage(message.text);

    final baseTextStyle = TextStyle(
      color: onBubbleColor,
      fontSize: baseFontSize,
      height: baseHeight,
    );

    final inlineCodeBg =
        isDark ? const Color(0xFF14111F) : const Color(0xFFF2EFFA);

    final styleSheet = MarkdownStyleSheet(
      p: baseTextStyle,
      pPadding: const EdgeInsets.only(bottom: 6),
      h1: baseTextStyle.copyWith(
        fontSize: baseFontSize * 1.45,
        fontWeight: FontWeight.bold,
      ),
      h2: baseTextStyle.copyWith(
        fontSize: baseFontSize * 1.28,
        fontWeight: FontWeight.bold,
      ),
      h3: baseTextStyle.copyWith(
        fontSize: baseFontSize * 1.15,
        fontWeight: FontWeight.w700,
      ),
      h4: baseTextStyle.copyWith(
        fontSize: baseFontSize * 1.05,
        fontWeight: FontWeight.w700,
      ),
      h5: baseTextStyle.copyWith(fontWeight: FontWeight.w600),
      h6: baseTextStyle.copyWith(
        fontWeight: FontWeight.w600,
        color: onBubbleColor.withAlpha(200),
      ),
      h1Padding: const EdgeInsets.only(top: 10, bottom: 6),
      h2Padding: const EdgeInsets.only(top: 10, bottom: 4),
      h3Padding: const EdgeInsets.only(top: 8, bottom: 4),
      strong: baseTextStyle.copyWith(fontWeight: FontWeight.bold),
      em: baseTextStyle.copyWith(fontStyle: FontStyle.italic),
      del: baseTextStyle.copyWith(decoration: TextDecoration.lineThrough),
      a: baseTextStyle.copyWith(
        color: isDark ? Colors.lightBlueAccent : theme.colorScheme.primary,
        decoration: TextDecoration.underline,
      ),
      code: TextStyle(
        fontFamily: 'monospace',
        fontSize: baseFontSize * 0.88,
        color: isDark ? const Color(0xFFE9D5FF) : const Color(0xFF5B21B6),
        backgroundColor: inlineCodeBg,
      ),
      codeblockDecoration: const BoxDecoration(),
      codeblockPadding: EdgeInsets.zero,
      blockquote: baseTextStyle.copyWith(
        color: onBubbleColor.withAlpha(200),
        fontStyle: FontStyle.italic,
      ),
      blockquotePadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      blockquoteDecoration: BoxDecoration(
        color: theme.colorScheme.primary.withAlpha(20),
        border: Border(
          left: BorderSide(
            color: theme.colorScheme.primary,
            width: 3,
          ),
        ),
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(6),
          bottomRight: Radius.circular(6),
        ),
      ),
      listBullet: baseTextStyle,
      listIndent: 20,
      blockSpacing: 8,
      tableHead: baseTextStyle.copyWith(fontWeight: FontWeight.bold),
      tableBody: baseTextStyle.copyWith(fontSize: baseFontSize * 0.92),
      tableBorder: TableBorder.all(
        color: theme.dividerColor.withAlpha(128),
        width: 1,
      ),
      tableCellsPadding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: theme.dividerColor.withAlpha(128),
            width: 1,
          ),
        ),
      ),
    );

    final messageService = context.read<ChatMessageService>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (parsed.thinking != null)
          _ThinkingBlock(
            thinking: parsed.thinking!,
            isThinkingNow: parsed.isThinkingNow,
          ),
        if (parsed.steps.isNotEmpty) _AgentStepsBlock(steps: parsed.steps),
        if (parsed.answer.isNotEmpty)
          SelectionArea(
            child: MarkdownBody(
              data: parsed.answer,
              selectable: false,
              fitContent: true,
              extensionSet: _buildMarkdownExtensionSet(),
              styleSheet: styleSheet,
              builders: {
                'pre': _PreCodeBlockBuilder(),
                'latexBlock': _LatexBlockBuilder(textStyle: baseTextStyle),
                'latexInline': _LatexInlineBuilder(textStyle: baseTextStyle),
              },
              onTapLink: (text, href, title) {
                if (href != null) {
                  launchUrlHelper(context, href);
                }
              },
            ),
          ),
        for (final action in parsed.actions)
          ActionConfirmationCard(
            actionItem: action,
            resolveAction: messageService.resolveClientAction,
            onUpdated: (updated) {
              final newText = _replaceClientActionInRaw(message.text, updated);
              messageService.updateMessageText(message, newText);
            },
            onExecuted: (updated, result) {
              messageService.handleManualActionExecuted(updated, result, l10n);
            },
          ),
      ],
    );
  }
}

class _AgentStepsBlock extends StatefulWidget {
  final List<_AgentStepItem> steps;

  const _AgentStepsBlock({required this.steps});

  @override
  State<_AgentStepsBlock> createState() => _AgentStepsBlockState();
}

class _AgentStepsBlockState extends State<_AgentStepsBlock> {
  bool _expanded = false;

  IconData _iconForTool(String name) {
    switch (name) {
      case 'manage_files':
        return Icons.folder_open_rounded;
      case 'process_image':
        return Icons.tune_rounded;
      case 'manage_archive':
        return Icons.folder_zip_outlined;
      case 'run_command':
        return Icons.terminal_rounded;
      case 'get_device_status':
        return Icons.devices_outlined;
      case 'check_network':
        return Icons.network_check_rounded;
      case 'web_search':
        return Icons.travel_explore_rounded;
      case 'fetch_url':
        return Icons.public_rounded;
      case 'save_memory':
      case 'list_memories':
      case 'delete_memory':
        return Icons.bookmark_outline_rounded;
      case 'search_chats':
        return Icons.manage_search_rounded;
      case 'read_chat_messages':
        return Icons.forum_outlined;
      case 'calculate':
        return Icons.calculate_outlined;
      case 'get_current_time':
        return Icons.schedule_rounded;
      case 'create_file':
        return Icons.description_outlined;
      case 'set_alarm':
        return Icons.alarm_rounded;
      case 'set_timer':
        return Icons.timer_outlined;
      case 'create_calendar_event':
        return Icons.event_rounded;
      case 'open_maps':
        return Icons.map_outlined;
      case 'draft_email':
        return Icons.email_outlined;
      case 'draft_sms':
        return Icons.sms_outlined;
      case 'open_url':
        return Icons.open_in_new_rounded;
      case 'toggle_flashlight':
        return Icons.flashlight_on_rounded;
      default:
        return Icons.build_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final dividerCol =
        isDark ? const Color(0x18FFFFFF) : const Color(0x1418182A);
    final mutedColor =
        isDark ? const Color(0xFFB6B6C4) : const Color(0xFF545468);
    final accentIconColor =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;

    final runningStep = widget.steps.cast<_AgentStepItem?>().firstWhere(
          (s) => s?.status == 'running',
          orElse: () => null,
        );
    final isRunning = runningStep != null;

    final headerText = isRunning
        ? '${runningStep.label}...'
        : widget.steps.length == 1
            ? widget.steps.first.label
            : 'Выполнено шагов: ${widget.steps.length}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ObsidianSurface(
        variant: ObsidianVariant.stepPill,
        borderRadius: BorderRadius.circular(_expanded ? 14 : 20),
        child: Column(
          crossAxisAlignment:
              _expanded ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                child: Row(
                  mainAxisSize: _expanded ? MainAxisSize.max : MainAxisSize.min,
                  children: [
                    if (isRunning)
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accentIconColor,
                        ),
                      )
                    else
                      Icon(
                        _iconForTool(widget.steps.last.name),
                        size: 15,
                        color: accentIconColor,
                      ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        headerText,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: mutedColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 17,
                      color: mutedColor.withAlpha(180),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Divider(height: 1, color: dividerCol),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(11, 7, 11, 9),
                    child: Column(
                      children: widget.steps.map((step) {
                        final isStepRunning = step.status == 'running';
                        final isStepError = step.status == 'error';
                        final doneColor = isDark
                            ? ObsidianColors.emeraldDark
                            : ObsidianColors.emeraldLight;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: isStepRunning
                                    ? SizedBox(
                                        width: 13,
                                        height: 13,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.8,
                                          color: accentIconColor,
                                        ),
                                      )
                                    : Icon(
                                        isStepError
                                            ? Icons.error_outline_rounded
                                            : Icons
                                                .check_circle_outline_rounded,
                                        size: 15,
                                        color: isStepError
                                            ? theme.colorScheme.error
                                            : doneColor,
                                      ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      step.label,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: mutedColor,
                                      ),
                                    ),
                                    if (step.summary.isNotEmpty)
                                      Text(
                                        step.summary,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedColor.withAlpha(190),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
              crossFadeState: _expanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 180),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThinkingBlock extends StatefulWidget {
  final String thinking;
  final bool isThinkingNow;

  const _ThinkingBlock({
    required this.thinking,
    required this.isThinkingNow,
  });

  @override
  State<_ThinkingBlock> createState() => _ThinkingBlockState();
}

class _ThinkingBlockState extends State<_ThinkingBlock> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final dividerCol =
        isDark ? const Color(0x18FFFFFF) : const Color(0x1418182A);
    final mutedColor =
        isDark ? const Color(0xFFB6B6C4) : const Color(0xFF545468);
    final accentIconColor =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;
    final inlineCodeBg =
        isDark ? const Color(0xFF14111F) : const Color(0xFFF2EFFA);

    final thinkingTextStyle = TextStyle(
      fontSize: 13,
      height: 1.45,
      color: theme.colorScheme.onSurfaceVariant,
    );

    final thinkingStyleSheet = MarkdownStyleSheet(
      p: thinkingTextStyle,
      pPadding: const EdgeInsets.only(bottom: 4),
      h1: thinkingTextStyle.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
      h2: thinkingTextStyle.copyWith(
          fontSize: 13.5, fontWeight: FontWeight.w600),
      h3: thinkingTextStyle.copyWith(fontWeight: FontWeight.w600),
      strong: thinkingTextStyle.copyWith(
        fontWeight: FontWeight.w600,
        color: mutedColor.withAlpha(235),
      ),
      em: thinkingTextStyle.copyWith(fontStyle: FontStyle.italic),
      listBullet: thinkingTextStyle,
      listIndent: 16,
      blockSpacing: 6,
      code: TextStyle(
        fontFamily: 'monospace',
        fontSize: 12,
        color: mutedColor,
        backgroundColor: inlineCodeBg,
      ),
      codeblockDecoration: BoxDecoration(
        color: inlineCodeBg,
        borderRadius: BorderRadius.circular(6),
      ),
      codeblockPadding: const EdgeInsets.all(8),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ObsidianSurface(
        variant: ObsidianVariant.stepPill,
        borderRadius: BorderRadius.circular(_expanded ? 14 : 20),
        child: Column(
          crossAxisAlignment:
              _expanded ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                child: Row(
                  mainAxisSize: _expanded ? MainAxisSize.max : MainAxisSize.min,
                  children: [
                    if (widget.isThinkingNow)
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accentIconColor,
                        ),
                      )
                    else
                      Icon(Icons.psychology_outlined,
                          size: 15.5, color: accentIconColor),
                    const SizedBox(width: 7),
                    Text(
                      widget.isThinkingNow ? 'Думаю...' : 'Ход мыслей',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: mutedColor,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 17,
                      color: mutedColor.withAlpha(180),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: widget.thinking.isEmpty
                  ? const SizedBox.shrink()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Divider(height: 1, color: dividerCol),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                          child: SelectionArea(
                            child: MarkdownBody(
                              data: widget.thinking,
                              selectable: false,
                              fitContent: true,
                              extensionSet: _buildMarkdownExtensionSet(),
                              styleSheet: thinkingStyleSheet,
                              builders: {
                                'latexBlock': _LatexBlockBuilder(
                                  textStyle: thinkingTextStyle,
                                ),
                                'latexInline': _LatexInlineBuilder(
                                  textStyle: thinkingTextStyle,
                                ),
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
              crossFadeState: _expanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 180),
            ),
          ],
        ),
      ),
    );
  }
}

class _LatexBlockSyntax extends md.BlockSyntax {
  @override
  RegExp get pattern => RegExp(r'^\s*(\$\$|\\\[)');

  const _LatexBlockSyntax();

  @override
  bool canParse(md.BlockParser parser) {
    final trimmed = parser.current.content.trim();
    if (trimmed == r'$$' || trimmed == r'\[') return true;
    if (trimmed.startsWith(r'$$') &&
        trimmed.endsWith(r'$$') &&
        trimmed.length > 4) {
      return true;
    }
    if (trimmed.startsWith(r'\[') &&
        trimmed.endsWith(r'\]') &&
        trimmed.length > 4) {
      return true;
    }
    return false;
  }

  @override
  md.Node? parse(md.BlockParser parser) {
    final firstLine = parser.current.content.trim();
    final isBracket = firstLine.startsWith(r'\[');
    final openDelim = isBracket ? r'\[' : r'$$';
    final closeDelim = isBracket ? r'\]' : r'$$';

    final afterOpen = firstLine.substring(openDelim.length);
    if (afterOpen.endsWith(closeDelim) &&
        afterOpen.length > closeDelim.length) {
      final content = afterOpen
          .substring(0, afterOpen.length - closeDelim.length)
          .trim();
      parser.advance();
      return md.Element.text('latexBlock', content);
    }

    final buffer = StringBuffer();
    parser.advance();

    while (!parser.isDone) {
      final line = parser.current.content;
      final trimmed = line.trim();
      if (trimmed.endsWith(closeDelim)) {
        final beforeClose =
            trimmed.substring(0, trimmed.length - closeDelim.length).trim();
        if (beforeClose.isNotEmpty) {
          buffer.writeln(beforeClose);
        }
        parser.advance();
        break;
      }
      buffer.writeln(line);
      parser.advance();
    }

    return md.Element.text('latexBlock', buffer.toString().trim());
  }
}

class _LatexInlineSyntax extends md.InlineSyntax {
  _LatexInlineSyntax()
      : super(
          r'\$\$(.+?)(?<!\\)\$\$|\\\((.+?)\\\)|\\\[(.+?)\\\]|\$(?!\$)(?!\s)([^\$\n]+?)(?<!\s)(?<!\\)\$(?!\$)',
        );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final expr =
        (match.group(1) ?? match.group(2) ?? match.group(3) ?? match.group(4))
            ?.trim();
    if (expr == null || expr.isEmpty) return false;
    parser.addNode(md.Element.text('latexInline', expr));
    return true;
  }
}

class _LatexBlockBuilder extends MarkdownElementBuilder {
  final TextStyle textStyle;

  _LatexBlockBuilder({required this.textStyle});

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final expr = element.textContent.trim();
    if (expr.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Math.tex(
            expr,
            mathStyle: MathStyle.display,
            textStyle: textStyle,
            onErrorFallback: (_) => Text(expr, style: textStyle),
          ),
        ),
      ),
    );
  }
}

class _LatexInlineBuilder extends MarkdownElementBuilder {
  final TextStyle textStyle;

  _LatexInlineBuilder({required this.textStyle});

  @override
  bool isBlockElement() => false;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final expr = element.textContent.trim();
    if (expr.isEmpty) return null;
    final style = parentStyle ?? textStyle;
    return Math.tex(
      expr,
      mathStyle: MathStyle.text,
      textStyle: style,
      onErrorFallback: (_) => Text(expr, style: style),
    );
  }
}

class _PreCodeBlockBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    String language = '';
    final children = element.children;
    if (children != null && children.isNotEmpty) {
      final first = children.first;
      if (first is md.Element && first.attributes['class'] != null) {
        final classAttr = first.attributes['class']!;
        if (classAttr.startsWith('language-')) {
          language = classAttr.substring('language-'.length);
        }
      }
    }

    final code = element.textContent.trimRight();
    return CodeBlock(code: code, language: language);
  }
}