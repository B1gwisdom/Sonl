/// 协议 §2.3 Message 模型（服务端消息）。
class Message {
  const Message({
    required this.id,
    required this.convId,
    required this.senderId,
    required this.seq,
    required this.type,
    required this.content,
    this.clientMsgId,
    required this.createdAt,
  });

  final String id;
  final String convId;
  final String senderId;
  final int seq;
  final String type;
  final String content;
  final String? clientMsgId;
  final int createdAt;

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'] as String? ?? '',
      convId: json['convId'] as String? ?? '',
      senderId: json['senderId'] as String? ?? '',
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      type: json['type'] as String? ?? 'text',
      content: json['content'] as String? ?? '',
      clientMsgId: json['clientMsgId'] as String?,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}
