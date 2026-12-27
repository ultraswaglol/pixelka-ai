import 'dart:async';

import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/settings_service.dart';
import 'package:ai_chat/src/providers/chat_message_service.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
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
  final ValueChanged<int>? onOpenOrganizer;

  const EmptyChatScreen({
    super.key,
    this.onPromptTap,
    this.onOpenOrganizer,
  });

  List<_QuickPrompt> _promptsForLocale(bool isEnglish) {
    if (isEnglish) {
      return const [
        _QuickPrompt(
          icon: Icons.checklist_rounded,
          title: 'My Organizer',
          subtitle: 'Lists & reminders',
          prompt: '',
        ),
        _QuickPrompt(
          icon: Icons.shopping_cart_outlined,
          title: 'Shopping list',
          subtitle: 'Add groceries',
          prompt: 'Add milk, bread and eggs to my shopping list',
        ),
        _QuickPrompt(
          icon: Icons.notifications_active_outlined,
          title: 'Reminder',
          subtitle: 'Phone notification',
          prompt: 'Remind me in 30 minutes to stretch and drink water',
        ),
        _QuickPrompt(
          icon: Icons.edit_note_rounded,
          title: 'Write a message',
          subtitle: 'Reply, post or letter',
          prompt:
              'Help me write a short polite message that I will be 15 minutes late',
        ),
        _QuickPrompt(
          icon: Icons.timer_outlined,
          title: '5 min timer',
          subtitle: 'Start on device',
          prompt: 'Set a timer for 5 minutes labeled Break',
        ),
        _QuickPrompt(
          icon: Icons.currency_exchange_rounded,
          title: 'Rates & news',
          subtitle: 'Fresh exchange rates & facts',
          prompt: 'What are today’s USD and EUR exchange rates?',
        ),
      ];
    }

    return const [
      _QuickPrompt(
        icon: Icons.checklist_rounded,
        title: 'Мои дела',
        subtitle: 'Списки и напоминания',
        prompt: '',
      ),
      _QuickPrompt(
        icon: Icons.shopping_cart_outlined,
        title: 'Список покупок',
        subtitle: 'Добавить продукты',
        prompt: 'Добавь в список покупок молоко, хлеб и яйца',
      ),
      _QuickPrompt(
        icon: Icons.notifications_active_outlined,
        title: 'Напоминание',
        subtitle: 'Придёт на телефон',
        prompt: 'Напомни мне через 30 минут размяться и выпить воды',
      ),
      _QuickPrompt(
        icon: Icons.edit_note_rounded,
        title: 'Написать текст',
        subtitle: 'Сообщение или объявление',
        prompt:
            'Помоги коротко и вежливо написать сообщение: я задержусь на 15 минут',
      ),
      _QuickPrompt(
        icon: Icons.timer_outlined,
        title: 'Таймер 5 мин',
        subtitle: 'Запустить на телефоне',
        prompt: 'Поставь таймер на 5 минут с подписью Перерыв',
      ),
      _QuickPrompt(
        icon: Icons.currency_exchange_rounded,
        title: 'Курсы валют и новости',
        subtitle: 'Свежие данные из сети',
        prompt: 'Какой сегодня курс доллара и евро?',
      ),
    ];
  }

  Widget _buildWideTile(
    ThemeData theme,
    _QuickPrompt item, {
    bool isAccent = false,
    VoidCallback? onTapOverride,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final accentIconColor =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;
    final neutralIconColor =
        isDark ? const Color(0xFFB4B4C2) : const Color(0xFF5C5C70);

    return ObsidianSurface(
      variant: isAccent ? ObsidianVariant.accent : ObsidianVariant.neutral,
      borderRadius: BorderRadius.circular(20),
      glowAlignment: const Alignment(-0.7, -1.0),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      onTap: onTapOverride ??
          (onPromptTap == null ? null : () => onPromptTap!(item.prompt)),
      child: Row(
        children: [
          Icon(
            item.icon,
            size: 21,
            color: isAccent ? accentIconColor : neutralIconColor,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  item.subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 12.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: isAccent
                ? accentIconColor
                : theme.colorScheme.onSurfaceVariant.withAlpha(165),
          ),
        ],
      ),
    );
  }

  Widget _buildSquareTile(ThemeData theme, _QuickPrompt item) {
    final isDark = theme.brightness == Brightness.dark;
    final iconColor =
        isDark ? const Color(0xFFB4B4C2) : const Color(0xFF5C5C70);

    return ObsidianSurface(
      variant: ObsidianVariant.neutral,
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.all(14),
      onTap: onPromptTap == null ? null : () => onPromptTap!(item.prompt),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            item.icon,
            size: 20,
            color: iconColor,
          ),
          const SizedBox(height: 12),
          Text(
            item.title,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final prompts = _promptsForLocale(isEnglish);

    return Align(
      alignment: Alignment.center,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isEnglish ? 'How can I help?' : 'Чем помочь?',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isEnglish
                  ? 'Lists, reminders, search & everyday help — by text or voice'
                  : 'Списки, напоминания, поиск и помощь на каждый день — текстом или голосом',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 13.8,
              ),
            ),
            const SizedBox(height: 22),
            _buildWideTile(
              theme,
              prompts[0],
              isAccent: true,
              onTapOverride: onOpenOrganizer == null
                  ? null
                  : () => onOpenOrganizer!(0),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _buildSquareTile(theme, prompts[1])),
                const SizedBox(width: 10),
                Expanded(child: _buildSquareTile(theme, prompts[2])),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _buildSquareTile(theme, prompts[3])),
                const SizedBox(width: 10),
                Expanded(child: _buildSquareTile(theme, prompts[4])),
              ],
            ),
            const SizedBox(height: 10),
            _buildWideTile(theme, prompts[5]),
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
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11.5,
              color: theme.colorScheme.onSurfaceVariant.withAlpha(185),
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

    final theme = Theme.of(context);
    final label =
        messageService.transcriptionStatus ?? _phrases[_currentPhraseIndex];

    if (settings.chatLayoutStyle == ChatLayoutStyle.messenger) {
      return Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.82,
          ),
          child: ObsidianSurface(
            variant: ObsidianVariant.stepPill,
            borderRadius: BorderRadius.circular(999),
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _PulseDotsIndicator(),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _buildElapsedBadge(messageService, theme),
              ],
            ),
          ),
        ),
      );
    }

    return ObsidianSurface(
      variant: ObsidianVariant.stepPill,
      borderRadius: BorderRadius.circular(16),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          const _PulseDotsIndicator(),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 13.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          _buildElapsedBadge(messageService, theme),
        ],
      ),
    );
  }
}

class _PulseDotsIndicator extends StatefulWidget {
  const _PulseDotsIndicator();

  @override
  State<_PulseDotsIndicator> createState() => _PulseDotsIndicatorState();
}

class _PulseDotsIndicatorState extends State<_PulseDotsIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dotA = isDark ? ObsidianColors.lavender : ObsidianColors.primary;
    final dotB = isDark ? ObsidianColors.primary : ObsidianColors.primaryDeep;
    final dotC = isDark ? ObsidianColors.tealDark : ObsidianColors.tealLight;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _GlowingDot(
            controller: _controller,
            interval: const Interval(0.0, 0.55),
            dotColor: dotA),
        _GlowingDot(
            controller: _controller,
            interval: const Interval(0.2, 0.75),
            dotColor: dotB),
        _GlowingDot(
            controller: _controller,
            interval: const Interval(0.4, 0.95),
            dotColor: dotC),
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
          tween: Tween<double>(begin: 0.25, end: 1.0)
              .chain(CurveTween(curve: Curves.easeIn)),
          weight: 50),
      TweenSequenceItem(
          tween: Tween<double>(begin: 1.0, end: 0.25)
              .chain(CurveTween(curve: Curves.easeOut)),
          weight: 50),
    ]).animate(CurvedAnimation(parent: controller, curve: interval));

    return FadeTransition(
      opacity: animation,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2.0),
        child: Container(
          width: 5.5,
          height: 5.5,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
