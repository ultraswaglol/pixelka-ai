import 'dart:async';
import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/subscription_service.dart';
import 'package:ai_chat/src/models/chat_item.dart';
import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/providers/chat_message_service.dart';
import 'package:ai_chat/src/providers/chat_session_service.dart';
import 'package:ai_chat/src/widgets/chat_drawer.dart';
import 'package:ai_chat/src/widgets/chat_input_area.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'chat/chat_logic_mixin.dart';
import 'chat/chat_widgets.dart';
import 'profile_page.dart';

import 'chat/list/chat_list_view.dart';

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
  String? _lastProcessedChatId;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_scrollListener);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final sessionService = context.read<ChatSessionService>();
        final messageService = context.read<ChatMessageService>();

        messageService.onLimitReachedCallback = () {
          if (mounted) {
            context.read<SubscriptionService>().showLimitResetOffer(context);
          }
        };

        if (sessionService.chatSessions.isEmpty && !sessionService.isLoading) {
          final l10n = AppLocalizations.of(context)!;
          sessionService.createNewChat(l10n.newChat);
        }

        _updateList(sessionService, forceUpdate: true);
        sessionService.addListener(_onChatUpdate);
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
      return items.reversed.toList();
    } catch (e) {
      debugPrint("Error calculating items: $e");
      return [];
    }
  }

  void _scrollListener() {
    if (!mounted) return;
    final shouldShow = _scrollController.hasClients &&
        _scrollController.position.pixels < -300;
    if (shouldShow != _showScrollDownButton) {
      setState(() => _showScrollDownButton = shouldShow);
    }
  }

  void _onChatUpdate() {
    if (!mounted) return;
    final sessionService = context.read<ChatSessionService>();
    _updateList(sessionService);
  }

  void _updateList(ChatSessionService sessionService,
      {bool forceUpdate = false}) {
    final currentChatId = sessionService.selectedChatId;
    final bool chatChanged = currentChatId != _lastProcessedChatId;

    if (chatChanged) {
      _lastProcessedChatId = currentChatId;
    }

    final newItems = _calculateGroupedItems(sessionService);

    if (kIsWeb) {
      setState(() {
        _currentItems = newItems;
      });
      if (chatChanged || forceUpdate) {
        Future.delayed(const Duration(milliseconds: 50), scrollToBottom);
      } else {
        _checkAndScrollToBottom();
      }
      return;
    }

    if (chatChanged || forceUpdate) {
      setState(() {
        _currentItems = newItems;
      });
      return;
    }

    final int oldLength = _currentItems.length;
    final int newLength = newItems.length;
    final int diff = newLength - oldLength;

    if (newLength < oldLength) {
      setState(() {
        _currentItems = newItems;
      });
    } else if (diff > 0 && diff <= 3) {
      for (int i = 0; i < diff; i++) {
        final itemIndexInNewList = (diff - 1) - i;
        final itemToAdd = newItems[itemIndexInNewList];
        _currentItems.insert(0, itemToAdd);
        _listKey.currentState
            ?.insertItem(0, duration: const Duration(milliseconds: 300));
      }
    } else if (diff != 0) {
      setState(() {
        _currentItems = newItems;
      });
    }

    _checkAndScrollToBottom();
  }

  void _checkAndScrollToBottom() {
    final messageService = context.read<ChatMessageService>();
    if (messageService.isTyping &&
        _scrollController.hasClients &&
        _scrollController.position.pixels > -100) {
      Future.delayed(const Duration(milliseconds: 100), scrollToBottom);
    }
  }

  @override
  void scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(0.0,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final sessionService = context.watch<ChatSessionService>();
    final messageService = context.watch<ChatMessageService>();

    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth > 900;

    final chatContent = Stack(
      children: [
        Column(
          children: [
            Expanded(
              child: _currentItems.isEmpty
                  ? const ResponsiveCenter(child: EmptyChatScreen())
                  : ChatListView(
                      scrollController: _scrollController,
                      items: _currentItems,
                      listKey: _listKey,
                    ),
            ),
            if (messageService.isTyping)
              const ResponsiveCenter(child: TypingIndicator()),
            ResponsiveCenter(
              child: ChatInputArea(
                isBotTyping: messageService.isTyping,
                onSendText: messageService.handleSendMessage,
                onSendImage: messageService.sendImageMessage,
                onSendVoice: messageService.sendVoiceMessage,
                onScrollToBottom: scrollToBottom,
              ),
            ),
          ],
        ),
        if (_showScrollDownButton)
          Positioned(
            bottom: 90,
            right: 20,
            child: FloatingActionButton.small(
              onPressed: scrollToBottom,
              child: const Icon(Icons.arrow_downward_rounded),
            ),
          ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        leading: isDesktop ? const SizedBox() : null,
        title: Text(sessionService.currentChat?.title ?? l10n.appTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_outline_rounded),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (context) => const ProfilePage())),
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
