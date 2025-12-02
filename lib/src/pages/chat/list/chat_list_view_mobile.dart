import 'package:flutter/material.dart';
import 'package:ai_chat/src/models/chat_item.dart';
import 'package:ai_chat/src/widgets/date_separator.dart';
import 'package:ai_chat/src/widgets/message_bubble.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';

class ChatListView extends StatelessWidget {
  final ScrollController scrollController;
  final List<ChatItem> items;
  final GlobalKey<AnimatedListState> listKey;

  const ChatListView({
    super.key,
    required this.scrollController,
    required this.items,
    required this.listKey,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedList(
      key: listKey,
      controller: scrollController,
      reverse: true,
      physics:
          const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      initialItemCount: items.length,
      itemBuilder: (context, index, animation) {
        if (index >= items.length) return const SizedBox.shrink();

        final item = items[index];
        final child = item is MessageItem
            ? MessageBubble(message: item.message)
            : DateSeparator(date: (item as SeparatorItem).date);

        return ResponsiveCenter(
          child: _AnimatedListItem(animation: animation, child: child),
        );
      },
    );
  }
}

class _AnimatedListItem extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;
  const _AnimatedListItem({required this.animation, required this.child});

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
