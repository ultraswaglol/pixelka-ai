import 'dart:async';

import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/settings_service.dart';
import 'package:ai_chat/src/providers/chat_message_service.dart';
import 'package:material_ui/material_ui.dart';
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

class _QuickPrompt {
  final IconData icon;
  final String title;
  final String subtitle;
  final String prompt;

  const _QuickPrompt({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.prompt,
  });
}

class EmptyChatScreen extends StatelessWidget {
  final ValueChanged<String>? onPromptTap;

  const EmptyChatScreen({super.key, this.onPromptTap});

  List<_QuickPrompt> _promptsForLocale(bool isEnglish) {
    if (isEnglish) {
      return const [
        _QuickPrompt(
          icon: Icons.travel_explore_rounded,
          title: 'Web Search',
          subtitle: 'Check live tech news',
          prompt: 'Search the web for the latest AI tech news and summarize it briefly',
        ),
        _QuickPrompt(
          icon: Icons.psychology_alt_outlined,
          title: 'Check Memory',
          subtitle: 'What you know about me',
          prompt: 'Check what you remember about me',
        ),
        _QuickPrompt(
          icon: Icons.timer_outlined,
          title: 'Set a Timer',
          subtitle: '5 min break',
          prompt: 'Set a timer for 5 minutes labeled Break',
        ),
        _QuickPrompt(
          icon: Icons.event_rounded,
          title: 'Calendar Event',
          subtitle: 'Schedule tomorrow at 15:00',
          prompt: 'Create a calendar event tomorrow at 15:00 titled Project Sync',
        ),
        _QuickPrompt(
          icon: Icons.description_outlined,
          title: 'Create Document',
          subtitle: 'Generate a .docx checklist',
          prompt: 'Create a docx file with a productive morning checklist',
        ),
        _QuickPrompt(
          icon: Icons.map_outlined,
          title: 'Open Maps',
          subtitle: 'Find a location',
          prompt: 'Open Central Park on the map',
        ),
      ];
    }

    return const [
      _QuickPrompt(
        icon: Icons.travel_explore_rounded,
        title: 'Найти в сети',
        subtitle: 'Актуальный курс валют',
        prompt: 'Найди актуальный курс доллара и евро на сегодня',
      ),
      _QuickPrompt(
        icon: Icons.psychology_alt_outlined,
        title: 'Моя память',
        subtitle: 'Что ты обо мне помнишь',
        prompt: 'Проверь, что ты обо мне помнишь',
      ),
      _QuickPrompt(
        icon: Icons.timer_outlined,
        title: 'Таймер на 5 мин',
        subtitle: 'Запустить на устройстве',
        prompt: 'Поставь таймер на 5 минут с подписью Перерыв',
      ),
      _QuickPrompt(
        icon: Icons.event_rounded,
        title: 'Встреча в календаре',
        subtitle: 'На завтра в 15:00',
        prompt: 'Создай встречу в календаре завтра в 15:00 — Созвон',
      ),
      _QuickPrompt(
        icon: Icons.description_outlined,
        title: 'Создать DOCX',
        subtitle: 'Чек-лист продуктивного утра',
        prompt: 'Создай docx-файл с чек-листом продуктивного утра',
      ),
      _QuickPrompt(
        icon: Icons.map_outlined,
        title: 'Открыть карты',
        subtitle: 'Найти адрес или место',
        prompt: 'Открой на карте Красную площадь',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final prompts = _promptsForLocale(isEnglish);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.auto_awesome_rounded,
              size: 54,
              color: theme.colorScheme.primary.withAlpha(210),
            ),
            const SizedBox(height: 14),
            Text(l10n.emptyChatTitle, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              l10n.emptyChatSubtitle,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurface.withAlpha(153),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            LayoutBuilder(
              builder: (context, constraints) {
                final maxW = constraints.maxWidth;
                final double cardWidth = maxW >= 560
                    ? (maxW - 20) / 3
                    : maxW >= 340
                        ? (maxW - 10) / 2
                        : maxW;

                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: prompts.map((item) {
                    return SizedBox(
                      width: cardWidth.clamp(150, 240),
                      child: Material(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: onPromptTap == null
                              ? null
                              : () => onPromptTap!(item.prompt),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: theme.dividerColor.withAlpha(120),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  item.icon,
                                  size: 20,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  item.title,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.subtitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 12,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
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

  String _formatElapsed(Duration d) {
    if (d.inMilliseconds < 100) return '';
    if (d.inSeconds < 60) {
      return '${(d.inMilliseconds / 1000).toStringAsFixed(1)} с';
    }
    final mins = d.inMinutes;
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minsм $secsс';
  }

  Widget _buildElapsedBadge(
    ChatMessageService messageService,
    ThemeData theme,
  ) {
    return ValueListenableBuilder<Duration>(
      valueListenable: messageService.typingDurationNotifier,
      builder: (context, duration, _) {
        final formatted = _formatElapsed(duration);
        if (formatted.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Text(
            formatted,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withAlpha(180),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        );
      },
    );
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
      color: theme.colorScheme.onSurfaceVariant,
      fontStyle: FontStyle.italic,
    );

    const bubbleRadius = Radius.circular(20.0);
    const borderRadius = BorderRadius.only(
      topLeft: bubbleRadius,
      topRight: bubbleRadius,
      bottomLeft: Radius.circular(4),
      bottomRight: bubbleRadius,
    );

    final label =
        messageService.transcriptionStatus ?? _phrases[_currentPhraseIndex];

    final contentWidget = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _GeminiTypingIndicator(),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            label,
            style: textStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        _buildElapsedBadge(messageService, theme),
      ],
    );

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
      color: theme.colorScheme.onSurfaceVariant,
      fontStyle: FontStyle.italic,
    );

    final label =
        messageService.transcriptionStatus ?? _phrases[_currentPhraseIndex];

    final contentWidget = Row(
      children: [
        const _GeminiTypingIndicator(),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: textStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        _buildElapsedBadge(messageService, theme),
      ],
    );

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