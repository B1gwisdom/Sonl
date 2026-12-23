import 'chat_message.dart';

/// 一页按 seq 升序排列的历史消息。
class ChatHistoryPage {
  const ChatHistoryPage({required this.messages, required this.hasMore});

  final List<ChatMessage> messages;
  final bool hasMore;
}

typedef LoadChatHistory = Future<ChatHistoryPage> Function(int beforeSeq);
