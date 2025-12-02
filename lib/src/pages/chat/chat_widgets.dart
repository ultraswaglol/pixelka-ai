import 'dart:async';
import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/settings_service.dart';
import 'package:ai_chat/src/providers/chat_message_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class AnimatedListItem extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;
  const AnimatedListItem(
      {super.key, required this.animation, required this.child});

  @override
  Widget build(BuildContext context) {
    final slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.5),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutQuad));
    final fadeAnimation =
        CurvedAnimation(parent: animation, curve: Curves.easeOutQuad);
    return FadeTransition(
      opacity: fadeAnimation,
      child: SlideTransition(position: slideAnimation, child: child),
    );
  }
}

class EmptyChatScreen extends StatelessWidget {
  const EmptyChatScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.chat_bubble_outline,
              size: 70, color: theme.colorScheme.onSurface.withAlpha(102)),
          const SizedBox(height: 16),
          Text(l10n.emptyChatTitle, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Text(
              l10n.emptyChatSubtitle,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurface.withAlpha(153),
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class TypingIndicator extends StatefulWidget {
  const TypingIndicator({super.key});

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator> {
  Timer? _timer;
  int _currentPhraseIndex = 0;
  List<String> _phrases = [];

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l10n = AppLocalizations.of(context)!;
    _phrases = l10n.loadingPhrases.split('|');
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (mounted && _phrases.isNotEmpty) {
        setState(() {
          _currentPhraseIndex = (_currentPhraseIndex + 1) % _phrases.length;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final messageService = context.watch<ChatMessageService>();

    if (!messageService.isTyping || _phrases.isEmpty) {
      return const SizedBox.shrink();
    }

    if (settings.chatLayoutStyle == ChatLayoutStyle.messenger) {
      return _buildMessengerIndicator(context);
    } else {
      return _buildFullWidthIndicator(context);
    }
  }

  Widget _buildMessengerIndicator(BuildContext context) {
    final messageService = context.watch<ChatMessageService>();
    final theme = Theme.of(context);

    final cardColor = theme.colorScheme.surface;
    final borderColor = theme.dividerColor.withAlpha(128);
    final textStyle = theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic);

    const bubbleRadius = Radius.circular(20.0);
    const borderRadius = BorderRadius.only(
      topLeft: bubbleRadius,
      topRight: bubbleRadius,
      bottomLeft: Radius.circular(4),
      bottomRight: bubbleRadius,
    );

    Widget contentWidget;
    if (messageService.transcriptionStatus != null) {
      contentWidget =
          Text(messageService.transcriptionStatus!, style: textStyle);
    } else {
      contentWidget = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _GeminiTypingIndicator(),
          const SizedBox(width: 12),
          Text(_phrases[_currentPhraseIndex], style: textStyle),
        ],
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: borderRadius,
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: contentWidget,
        ),
      ),
    );
  }

  Widget _buildFullWidthIndicator(BuildContext context) {
    final messageService = context.watch<ChatMessageService>();
    final theme = Theme.of(context);

    final cardColor = theme.colorScheme.surface;
    final borderColor = theme.dividerColor.withAlpha(128);
    final textStyle = theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic);

    Widget contentWidget;
    if (messageService.transcriptionStatus != null) {
      contentWidget =
          Text(messageService.transcriptionStatus!, style: textStyle);
    } else {
      contentWidget = Row(
        children: [
          const _GeminiTypingIndicator(),
          const SizedBox(width: 12),
          Expanded(
              child: Text(_phrases[_currentPhraseIndex], style: textStyle)),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: cardColor,
        border: Border(
          top: BorderSide(color: borderColor, width: 1.5),
          bottom: BorderSide(color: borderColor, width: 1.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: contentWidget,
      ),
    );
  }
}

class _GeminiTypingIndicator extends StatefulWidget {
  const _GeminiTypingIndicator();

  @override
  State<_GeminiTypingIndicator> createState() => _GeminiTypingIndicatorState();
}

class _GeminiTypingIndicatorState extends State<_GeminiTypingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dotColor = theme.colorScheme.onSurfaceVariant;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RotationTransition(
          turns: _controller,
          child: Icon(
            Icons.settings_rounded,
            size: 18,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(width: 12),
        _GlowingDot(
            controller: _controller,
            interval: const Interval(0.0, 0.5),
            dotColor: dotColor),
        _GlowingDot(
            controller: _controller,
            interval: const Interval(0.2, 0.7),
            dotColor: dotColor),
        _GlowingDot(
            controller: _controller,
            interval: const Interval(0.4, 0.9),
            dotColor: dotColor),
      ],
    );
  }
}

class _GlowingDot extends StatelessWidget {
  final AnimationController controller;
  final Interval interval;
  final Color dotColor;

  const _GlowingDot({
    required this.controller,
    required this.interval,
    required this.dotColor,
  });

  @override
  Widget build(BuildContext context) {
    final animation = TweenSequence([
      TweenSequenceItem(
          tween: Tween<double>(begin: 0.2, end: 1.0)
              .chain(CurveTween(curve: Curves.easeIn)),
          weight: 50),
      TweenSequenceItem(
          tween: Tween<double>(begin: 1.0, end: 0.2)
              .chain(CurveTween(curve: Curves.easeOut)),
          weight: 50),
    ]).animate(CurvedAnimation(parent: controller, curve: interval));

    return FadeTransition(
      opacity: animation,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2.0),
        child: Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
