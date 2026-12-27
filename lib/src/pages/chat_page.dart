import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/api_endpoint_manager.dart';
import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:ai_chat/src/data/services/organizer_service.dart';
import 'package:ai_chat/src/data/services/quota_service.dart';
import 'package:ai_chat/src/models/chat_item.dart';
import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/providers/chat_message_service.dart';
import 'package:ai_chat/src/providers/chat_session_service.dart';
import 'package:ai_chat/src/widgets/chat_drawer.dart';
import 'package:ai_chat/src/widgets/chat_input_area.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'chat/chat_logic_mixin.dart';
import 'chat/chat_widgets.dart';
import 'chat/list/chat_list_view.dart';
import 'organizer_page.dart';
import 'profile_page.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage>
    with ChatLogic
    implements ChatScroller {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey<AnimatedListState> _listKey = GlobalKey<AnimatedListState>();

  List<ChatItem> _currentItems = [];
  bool _showScrollDownButton = false;
  bool _isAutoScrollEnabled = true;
  String? _lastProcessedChatId;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_scrollListener);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final sessionService = context.read<ChatSessionService>();
        _updateList(sessionService, forceUpdate: true);
        sessionService.addListener(_onChatUpdate);
        // Тихая фоновая синхронизация напоминаний для локальных уведомлений
        OrganizerService().fetchReminders(syncLocal: true).catchError((_) {
          return <ReminderItem>[];
        });
        final userId = context.read<AuthService>().userId;
        context.read<QuotaService>().refresh(userId: userId);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_scrollListener);
    _scrollController.dispose();
    try {
      if (mounted) {
        context.read<ChatSessionService>().removeListener(_onChatUpdate);
      }
    } catch (_) {}
    super.dispose();
  }

  List<ChatItem> _calculateGroupedItems(ChatSessionService sessionService) {
    try {
      final rawMessages = sessionService.currentChat?.messages;
      if (rawMessages == null) return [];

      final messages = rawMessages.cast<ChatMessage>().toList();
      if (messages.isEmpty) return [];

      final List<ChatItem> items = [];
      final Map<DateTime, List<ChatMessage>> groupedByDay = {};

      for (final message in messages) {
        final date = DateTime(message.timestamp.year, message.timestamp.month,
            message.timestamp.day);
        groupedByDay.putIfAbsent(date, () => []).add(message);
      }

      final sortedDates = groupedByDay.keys.toList()..sort();

      for (final date in sortedDates) {
        items.add(SeparatorItem(groupedByDay[date]!.first.timestamp));
        for (final message in groupedByDay[date]!) {
          items.add(MessageItem(message));
        }
      }
      return items;
    } catch (e) {
      debugPrint('Error calculating items: $e');
      return [];
    }
  }

  void _scrollListener() {
    if (!mounted || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final distanceFromBottom = pos.maxScrollExtent - pos.pixels;

    if (distanceFromBottom <= 16 && !_isAutoScrollEnabled) {
      _isAutoScrollEnabled = true;
    }

    final shouldShow = distanceFromBottom > 300;
    if (shouldShow != _showScrollDownButton) {
      setState(() => _showScrollDownButton = shouldShow);
    }
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent && event.scrollDelta.dy < 0) {
      _isAutoScrollEnabled = false;
    }
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (!_scrollController.hasClients) return false;

    if (notification is UserScrollNotification) {
      if (notification.direction == ScrollDirection.forward) {
        _isAutoScrollEnabled = false;
      } else if (notification.direction == ScrollDirection.reverse) {
        final pos = _scrollController.position;
        if (pos.maxScrollExtent - pos.pixels <= 24) {
          _isAutoScrollEnabled = true;
        }
      }
    } else if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _isAutoScrollEnabled = false;
    } else if (notification is ScrollUpdateNotification &&
        notification.scrollDelta != null &&
        notification.scrollDelta! < 0) {
      _isAutoScrollEnabled = false;
    }
    return false;
  }

  void _onChatUpdate() {
    if (!mounted) return;
    final sessionService = context.read<ChatSessionService>();
    _updateList(sessionService);
  }

  void _jumpToBottomAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isAutoScrollEnabled || !_scrollController.hasClients) {
        return;
      }
      final maxExtent = _scrollController.position.maxScrollExtent;
      if (_scrollController.position.pixels < maxExtent) {
        _scrollController.jumpTo(maxExtent);
      }
    });
  }

  void _updateList(ChatSessionService sessionService,
      {bool forceUpdate = false}) {
    final currentChatId = sessionService.selectedChatId;
    final bool chatChanged = currentChatId != _lastProcessedChatId;

    if (chatChanged) {
      _lastProcessedChatId = currentChatId;
      _isAutoScrollEnabled = true;
    }

    final newItems = _calculateGroupedItems(sessionService);

    setState(() {
      _currentItems = newItems;
    });

    if (chatChanged || forceUpdate || _isAutoScrollEnabled) {
      _jumpToBottomAfterFrame();
    }
  }

  @override
  void scrollToBottom() {
    _isAutoScrollEnabled = true;
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final sessionService = context.watch<ChatSessionService>();
    final messageService = context.watch<ChatMessageService>();

    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth > 900;

    final showTypingIndicator = messageService.isWaitingFirstToken ||
        messageService.transcriptionStatus != null;

    final chatContent = Stack(
      children: [
        Column(
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: ApiEndpointManager.instance.isUsingFallback,
              builder: (context, usingFallback, _) {
                if (!usingFallback) return const SizedBox.shrink();
                final cs = Theme.of(context).colorScheme;
                return Material(
                  color: cs.secondaryContainer.withAlpha(180),
                  child: InkWell(
                    onTap: () => ApiEndpointManager.instance.probePrimaryHealth(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      child: Row(
                        children: [
                          Icon(
                            Icons.cloud_done_outlined,
                            size: 15,
                            color: cs.onSecondaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Резервный сервер: чат, фото и голос работают (органайзер и память временно недоступны)',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: cs.onSecondaryContainer),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            Expanded(
              child: _currentItems.isEmpty
                  ? ResponsiveCenter(
                      child: EmptyChatScreen(
                        onOpenOrganizer: (tab) => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => OrganizerPage(initialTab: tab),
                          ),
                        ),
                        onPromptTap: messageService.isTyping
                            ? null
                            : (prompt) {
                                messageService.handleSendMessage(prompt, l10n);
                                Future.delayed(
                                  const Duration(milliseconds: 50),
                                  scrollToBottom,
                                );
                              },
                      ),
                    )
                  : Listener(
                      onPointerSignal: _handlePointerSignal,
                      child: NotificationListener<ScrollNotification>(
                        onNotification: _handleScrollNotification,
                        child: ChatListView(
                          scrollController: _scrollController,
                          items: _currentItems,
                          listKey: _listKey,
                        ),
                      ),
                    ),
            ),
            if (showTypingIndicator)
              const ResponsiveCenter(child: TypingIndicator()),
            Consumer<QuotaService>(
              builder: (context, quotaService, _) {
                if (!quotaService.isMobileQuotaPlatform ||
                    !quotaService.isExhausted) {
                  return const SizedBox.shrink();
                }
                final quota = quotaService.quota;
                final theme = Theme.of(context);
                return ResponsiveCenter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: ObsidianSurface(
                      variant: ObsidianVariant.neutral,
                      borderRadius: BorderRadius.circular(16),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Дневной лимит исчерпан (0 / ${quota.totalLimit}). Посмотрите рекламу, чтобы получить +${quota.rewardBonus} запросов.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface,
                                height: 1.3,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton(
                            onPressed: quotaService.isClaimingReward
                                ? null
                                : () async {
                                    final userId =
                                        context.read<AuthService>().userId;
                                    final res =
                                        await quotaService.claimAdReward(
                                      userId: userId,
                                      placement: 'chat_limit_banner',
                                    );
                                    if (!context.mounted) return;
                                    final String msg;
                                    switch (res) {
                                      case QuotaClaimResult.success:
                                        msg =
                                            'Начислено +${quota.rewardBonus} запросов.';
                                      case QuotaClaimResult.dismissed:
                                        msg =
                                            'Досмотрите видео до конца, чтобы получить запросы.';
                                      case QuotaClaimResult.adNotAvailable:
                                        msg =
                                            'Реклама временно недоступна. Попробуйте чуть позже.';
                                      case QuotaClaimResult.unsupportedPlatform:
                                        msg =
                                            'Просмотр рекламы доступен только в мобильном приложении.';
                                      case QuotaClaimResult.networkError:
                                        msg =
                                            'Не удалось начислить запросы. Проверьте сеть.';
                                    }
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(msg)),
                                    );
                                  },
                            child: quotaService.isClaimingReward
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text('+${quota.rewardBonus}'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            ResponsiveCenter(
              child: ChatInputArea(
                isBotTyping: messageService.isTyping,
                onSendText: messageService.handleSendMessage,
                onSendImage: messageService.sendImageMessage,
                onSendFile: messageService.sendFileMessage,
                onSendVoice: messageService.sendVoiceMessage,
                onStopGeneration: messageService.stopGeneration,
                onScrollToBottom: scrollToBottom,
              ),
            ),
          ],
        ),
        if (_showScrollDownButton)
          Positioned(
            bottom: 86,
            right: 16,
            child: ObsidianSurface(
              variant: ObsidianVariant.neutral,
              borderRadius: BorderRadius.circular(14),
              onTap: scrollToBottom,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.arrow_downward_rounded,
                  size: 19,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
      ],
    );

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasMessages = _currentItems.isNotEmpty;
    final pageBg = isDark
        ? Colors.black
        : (hasMessages
            ? ObsidianColors.lightChatBg
            : ObsidianColors.lightSoftBg);

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        leading: isDesktop ? const SizedBox() : null,
        title: Text(
          sessionService.currentChat?.title ?? l10n.appTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: (!isDark && hasMessages)
            ? PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Container(
                  height: 1,
                  color: const Color(0x0F18182A),
                ),
              )
            : null,
        actions: [
          IconButton(
            icon: Icon(
              Icons.checklist_rounded,
              size: 23,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            tooltip: 'Мои дела',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const OrganizerPage()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: IconButton(
              icon: Icon(
                Icons.account_circle_outlined,
                size: 24,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              tooltip: l10n.profileTitle,
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (context) => const ProfilePage())),
            ),
          ),
        ],
      ),
      drawer: isDesktop
          ? null
          : ChatDrawer(
              isLoading: sessionService.isLoading,
              chatSessions: sessionService.chatSessions,
              selectedChatId: sessionService.selectedChatId,
              onNewChat: createNewChat,
              onOpenOrganizer: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const OrganizerPage()),
                );
              },
              onChatSelected: selectChat,
              onChatDeleted: showDeleteConfirmationDialog,
              onChatLongPress: showChatActionsBottomSheet,
            ),
      body: SafeArea(
        child: isDesktop
            ? Row(
                children: [
                  SizedBox(
                    width: 300,
                    child: ChatDrawer(
                      isLoading: sessionService.isLoading,
                      chatSessions: sessionService.chatSessions,
                      selectedChatId: sessionService.selectedChatId,
                      onNewChat: createNewChat,
                      onOpenOrganizer: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const OrganizerPage()),
                      ),
                      onChatSelected: selectChat,
                      onChatDeleted: showDeleteConfirmationDialog,
                      onChatLongPress: showChatActionsBottomSheet,
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: chatContent),
                ],
              )
            : chatContent,
      ),
    );
  }
}