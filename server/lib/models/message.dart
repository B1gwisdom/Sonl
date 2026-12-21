/// 对外返回的消息模型（docs/protocol.md §2.3）。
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

  factory Message.fromRow(Map<String, Object?> row) {
    return Message(
      id: row['id'] as String,
      convId: row['conv_id'] as String,
      senderId: row['sender_id'] as String,
      seq: row['seq'] as int,
      type: row['type'] as String,
      content: row['content'] as String,
      clientMsgId: row['client_msg_id'] as String?,
      createdAt: row['created_at'] as int,
    );
  }

  final String id;
  final String convId;
  final String senderId;
  final int seq;
  final String type;
  final String content;
  final String? clientMsgId;
  final int createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'convId': convId,
        'senderId': senderId,
        'seq': seq,
        'type': type,
        'content': content,
        'clientMsgId': clientMsgId,
        'createdAt': createdAt,
      };
}
