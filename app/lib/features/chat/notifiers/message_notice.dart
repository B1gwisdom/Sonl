import '../chat_message.dart';

/// 应用收到一条消息时需要的会话和展示信息。
class MessageNotice {
  const MessageNotice({
    required this.convId,
    required this.conversationName,
    required this.senderName,
    required this.message,
    this.isGroup = false,
  });

  final String convId;
  final String conversationName;
  final String senderName;
  final ChatMessage message;
  final bool isGroup;

  String get title => isGroup ? conversationName : senderName;
  String get preview {
    final text = message.content.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.length > 80 ? '${text.substring(0, 80)}…' : text;
  }

  String get messageKey =>
      message.clientMsgId ?? message.serverId ?? message.id;
}
