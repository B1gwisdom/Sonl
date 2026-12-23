import 'dart:math';

import '../../data/models/message.dart';
import '../../data/repositories/conversation_repository.dart';

/// 重连后按协议 §5.4 以 `afterSeq` 分页补拉，直到返回不足一页。
class ChatHistorySync {
  ChatHistorySync({
    required this.repository,
    required this.convId,
    this.pageSize = 100,
  });

  final ConversationRepository repository;
  final String convId;
  final int pageSize;

  Future<List<Message>> pullAfter(int lastSeq) async {
    final result = <Message>[];
    var cursor = lastSeq;
    while (true) {
      final batch = await repository.listMessages(
        convId,
        afterSeq: cursor,
        limit: pageSize,
      );
      if (batch.isEmpty) break;
      result.addAll(batch);
      if (batch.length < pageSize) break;
      final maxSeq = batch.map((message) => message.seq).reduce(max);
      if (maxSeq <= cursor) break;
      cursor = maxSeq;
    }
    return result;
  }
}
