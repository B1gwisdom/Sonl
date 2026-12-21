import 'package:sqlite3/sqlite3.dart';

import '../http/api_exception.dart';
import '../models/message.dart';
import '../utils/ids.dart';
import 'conversation_service.dart';

/// 发送结果：ack 所需的消息与待推送接收者；幂等重发时 [duplicate] 为 true 且不重复推送。
class SendMessageResult {
  const SendMessageResult({
    required this.message,
    required this.recipientIds,
    required this.duplicate,
  });

  final Message message;
  final List<String> recipientIds;
  final bool duplicate;

  Map<String, dynamic> ackData() {
    final msg = message;
    return {
      'clientMsgId': msg.clientMsgId,
      'msgId': msg.id,
      'convId': msg.convId,
      'seq': msg.seq,
      'createdAt': msg.createdAt,
    };
  }
}

/// 消息发送事务、幂等去重与历史分页（docs/protocol.md §3.5 / §4.3）。
class MessageService {
  MessageService({required this.db, required this.conversationService});

  final Database db;
  final ConversationService conversationService;

  static const String _messageColumns =
      'id, conv_id, sender_id, seq, type, content, client_msg_id, created_at';

  /// 发送消息：校验 → 幂等 → 同事务分配 seq 落库 → 返回 ack 数据与接收者。
  SendMessageResult sendMessage({
    required String senderId,
    required Object? clientMsgId,
    required Object? convId,
    required Object? type,
    required Object? content,
  }) {
    final cleanClientMsgId = _validateClientMsgId(clientMsgId);
    final cleanConvId = _validateConvId(convId);
    final cleanType = _validateType(type);
    final cleanContent = _validateContent(content);

    conversationService.requireMember(cleanConvId, senderId);
    conversationService.requireSingleFriend(cleanConvId, senderId);

    final existing = _findByClientMsgId(cleanClientMsgId);
    if (existing != null) {
      return _resolveExisting(existing, senderId, cleanConvId);
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final messageId = generateId('msg_');
    final Message created;
    db.execute('BEGIN IMMEDIATE');
    try {
      // 事务内复查，避免并发写入导致同一 clientMsgId 产生两条。
      final raced = _findByClientMsgId(cleanClientMsgId);
      if (raced != null) {
        db.execute('ROLLBACK');
        return _resolveExisting(raced, senderId, cleanConvId);
      }

      final maxSeqRow = db.select(
        'SELECT COALESCE(MAX(seq), 0) AS max_seq FROM messages WHERE conv_id = ?',
        [cleanConvId],
      ).first;
      final seq = (maxSeqRow['max_seq'] as int) + 1;
      db.execute(
        'INSERT INTO messages '
        '(id, conv_id, sender_id, seq, type, content, client_msg_id, created_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          messageId,
          cleanConvId,
          senderId,
          seq,
          cleanType,
          cleanContent,
          cleanClientMsgId,
          now,
        ],
      );
      db.execute(
        'UPDATE conversations SET last_msg_at = ? WHERE id = ?',
        [now, cleanConvId],
      );
      db.execute('COMMIT');
      created = Message(
        id: messageId,
        convId: cleanConvId,
        senderId: senderId,
        seq: seq,
        type: cleanType,
        content: cleanContent,
        clientMsgId: cleanClientMsgId,
        createdAt: now,
      );
    } catch (_) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {
        // 事务已结束（例如已在复查分支回滚），忽略。
      }
      rethrow;
    }

    final recipientRows = db.select(
      'SELECT user_id FROM conversation_members WHERE conv_id = ? AND user_id != ?',
      [cleanConvId, senderId],
    );
    final recipientIds =
        recipientRows.map((row) => row['user_id'] as String).toList();
    return SendMessageResult(
      message: created,
      recipientIds: recipientIds,
      duplicate: false,
    );
  }

  /// 按协议 §3.5 查询历史消息，结果始终按 seq 升序。
  List<Message> listMessages({
    required String convId,
    required String userId,
    int? beforeSeq,
    int? afterSeq,
    int limit = 30,
  }) {
    conversationService.requireMember(convId, userId);
    if (beforeSeq != null && afterSeq != null) {
      throw ApiException.validation('beforeSeq 与 afterSeq 不能同时传');
    }
    if (limit < 1 || limit > 100) {
      throw ApiException.validation('limit 需在 1–100 之间');
    }
    if ((beforeSeq != null && beforeSeq < 0) ||
        (afterSeq != null && afterSeq < 0)) {
      throw ApiException.validation('seq 必须是非负整数');
    }

    if (afterSeq != null) {
      final rows = db.select(
        'SELECT $_messageColumns FROM messages '
        'WHERE conv_id = ? AND seq > ? ORDER BY seq ASC LIMIT ?',
        [convId, afterSeq, limit],
      );
      return _rowsToMessages(rows);
    }
    if (beforeSeq != null) {
      final rows = db.select(
        'SELECT $_messageColumns FROM messages '
        'WHERE conv_id = ? AND seq < ? ORDER BY seq DESC LIMIT ?',
        [convId, beforeSeq, limit],
      );
      return _rowsToMessages(rows).reversed.toList();
    }
    final rows = db.select(
      'SELECT $_messageColumns FROM messages '
      'WHERE conv_id = ? ORDER BY seq DESC LIMIT ?',
      [convId, limit],
    );
    return _rowsToMessages(rows).reversed.toList();
  }

  Message? _findByClientMsgId(String clientMsgId) {
    final rows = db.select(
      'SELECT $_messageColumns FROM messages '
      'WHERE client_msg_id = ? LIMIT 1',
      [clientMsgId],
    );
    if (rows.isEmpty) return null;
    return Message.fromRow(Map<String, Object?>.from(rows.first));
  }

  SendMessageResult _resolveExisting(
    Message existing,
    String senderId,
    String convId,
  ) {
    if (existing.senderId == senderId && existing.convId == convId) {
      return SendMessageResult(
        message: existing,
        recipientIds: const [],
        duplicate: true,
      );
    }
    throw ApiException.validation('clientMsgId 冲突');
  }

  List<Message> _rowsToMessages(ResultSet rows) {
    return rows
        .map((row) => Message.fromRow(Map<String, Object?>.from(row)))
        .toList();
  }

  String _validateClientMsgId(Object? value) {
    if (value is! String || value.trim().isEmpty) {
      throw ApiException.validation('clientMsgId 不能为空');
    }
    final id = value.trim();
    if (id.length > 128) {
      throw ApiException.validation('clientMsgId 过长');
    }
    return id;
  }

  String _validateConvId(Object? value) {
    if (value is! String || value.trim().isEmpty) {
      throw ApiException.validation('convId 不能为空');
    }
    return value.trim();
  }

  String _validateType(Object? value) {
    if (value is! String || value.isEmpty) {
      throw ApiException.validation('消息类型不能为空');
    }
    if (value != 'text') {
      throw ApiException.validation('暂不支持的消息类型：$value');
    }
    return value;
  }

  String _validateContent(Object? value) {
    if (value is! String) {
      throw ApiException.validation('消息内容必须是字符串');
    }
    final content = value.trim();
    if (content.isEmpty) {
      throw ApiException.validation('消息内容不能为空');
    }
    if (content.runes.length > 2000) {
      throw ApiException.validation('消息内容最多 2000 个字符');
    }
    return content;
  }
}
