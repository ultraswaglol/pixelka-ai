import 'package:ai_chat/src/models/chat_item.dart';
import 'package:ai_chat/src/widgets/date_separator.dart';
import 'package:ai_chat/src/widgets/message_bubble.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';
import 'package:material_ui/material_ui.dart';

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
    return Scrollbar(
      controller: scrollController,
      thumbVisibility: true,
      interactive: true,
      thickness: 8.0,
      radius: const Radius.circular(8.0),
      child: ListView.builder(
        controller: scrollController,
        reverse: false,
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final child = item is MessageItem
              ? MessageBubble(message: item.message)
              : DateSeparator(date: (item as SeparatorItem).date);
          return ResponsiveCenter(child: child);
        },
      ),
    );
  }
}