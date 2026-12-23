import 'chat_message.dart';

/// 本地性能走查数据，不会发送到服务端。
List<ChatMessage> createChatStressMessages({int count = 1000}) {
  final now = DateTime.now();
  return List.generate(count, (index) {
    final seq = index + 1;
    return ChatMessage(
      id: 'stress-$seq',
      seq: seq,
      isMine: seq.isEven,
      content: seq % 10 == 0 ? '第 $seq 条长消息。NaN' : '第 $seq 条模拟消息',
      createdAt: now.subtract(Duration(seconds: count - seq)),
    );
  });
}
