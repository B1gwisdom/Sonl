import '../../data/models/message.dart';

/// 本地消息的显示与发送状态。
enum MessageStatus { sending, sent, failed }

/// id 在重试和确认后保持不变，服务端字段单独保存。
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.content,
    required this.createdAt,
    required this.isMine,
    this.status = MessageStatus.sent,
    this.clientMsgId,
    this.serverId,
    this.seq,
    this.senderId,
    this.senderNickname,
    this.senderAvatar,
  });

  final String id;
  final String content;
  final DateTime createdAt;
  final bool isMine;
  final MessageStatus status;
  final String? clientMsgId;
  final String? serverId;
  final int? seq;
  final String? senderId;
  final String? senderNickname;
  final String? senderAvatar;

  /// 将服务端协议 Message（REST 历史或 WS `msg.new`）转为界面消息。
  factory ChatMessage.fromProtocol(
    Message message, {
    required String currentUserId,
    String? senderNickname,
    String? senderAvatar,
  }) {
    return ChatMessage(
      id: message.id,
      content: message.content,
      createdAt: DateTime.fromMillisecondsSinceEpoch(message.createdAt),
      isMine: message.senderId == currentUserId,
      status: MessageStatus.sent,
      clientMsgId: message.clientMsgId,
      serverId: message.id,
      seq: message.seq,
      senderId: message.senderId,
      senderNickname: senderNickname,
      senderAvatar: senderAvatar,
    );
  }

  ChatMessage copyWith({
    DateTime? createdAt,
    MessageStatus? status,
    String? serverId,
    int? seq,
  }) {
    return ChatMessage(
      id: id,
      content: content,
      createdAt: createdAt ?? this.createdAt,
      isMine: isMine,
      status: status ?? this.status,
      clientMsgId: clientMsgId,
      serverId: serverId ?? this.serverId,
      seq: seq ?? this.seq,
      senderId: senderId,
      senderNickname: senderNickname,
      senderAvatar: senderAvatar,
    );
  }
}
