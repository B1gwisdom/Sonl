import 'chat_message.dart';

/// 发送确认中与协议对应的字段。
class ChatAck {
  const ChatAck({
    required this.clientMsgId,
    required this.messageId,
    required this.seq,
    required this.createdAt,
  });

  final String clientMsgId;
  final String messageId;
  final int seq;
  final DateTime createdAt;
}

sealed class ChatEvent {
  const ChatEvent();
}

class IncomingMessage extends ChatEvent {
  const IncomingMessage(this.message);
  final ChatMessage message;
}

class RepeatedAck extends ChatEvent {
  const RepeatedAck(this.ack);
  final ChatAck ack;
}

/// C2 使用的传输接口，后续可由实时连接的适配器实现。
abstract interface class ChatTransport {
  Stream<ChatEvent> get events;
  Future<ChatAck> send(String convId, ChatMessage message);
  void dispose();
}
