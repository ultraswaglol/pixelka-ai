import 'chat_message.dart';

abstract class ChatItem {}

class MessageItem extends ChatItem {
  final ChatMessage message;
  MessageItem(this.message);
}

class SeparatorItem extends ChatItem {
  final DateTime date;
  SeparatorItem(this.date);
}
