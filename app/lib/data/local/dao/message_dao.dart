import 'package:sqflite/sqflite.dart';

import '../app_database.dart';
import '../models/local_models.dart';

/// 消息本地 DAO：乐观发送、ACK 落库、服务端补拉去重、分页读取。
class MessageDao {
  MessageDao([AppDatabase? database]) : _db = database ?? AppDatabase.instance;

  final AppDatabase _db;
  static const String table = 'messages_local';

  Future<Database> get _database => _db.database;

  Future<void> insertSending(LocalMessage message) async {
    final db = await _database;
    await db.insert(
      table,
      message.copyWith(status: 'sending', syncState: 1).toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> markAcked(
    String clientMsgId, {
    required String id,
    required int seq,
    required int createdAt,
  }) async {
    final db = await _database;
    await db.update(
      table,
      {
        'id': id,
        'seq': seq,
        'created_at': createdAt,
        'status': 'sent',
        'sync_state': 0,
      },
      where: 'client_msg_id = ?',
      whereArgs: [clientMsgId],
    );
  }

  Future<void> markFailed(String clientMsgId) async {
    final db = await _database;
    await db.update(
      table,
      {'status': 'failed', 'sync_state': 1},
      where: 'client_msg_id = ?',
      whereArgs: [clientMsgId],
    );
  }

  /// 服务端消息批量幂等写入；同一 client_msg_id 不重复，保留已有本地状态。
  Future<int> upsertFromServer(List<LocalMessage> messages) async {
    if (messages.isEmpty) return 0;
    final db = await _database;
    var inserted = 0;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final msg in messages) {
        final serverMsg = msg.copyWith(status: 'sent', syncState: 0);
        batch.insert(
          table,
          serverMsg.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        inserted++;
      }
      await batch.commit(noResult: true);
    });
    return inserted;
  }

  Future<LocalMessage?> byClientMsgId(String clientMsgId) async {
    final db = await _database;
    final rows = await db.query(
      table,
      where: 'client_msg_id = ?',
      whereArgs: [clientMsgId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LocalMessage.fromMap(rows.first);
  }

  /// 上滑加载历史：返回早于 [beforeSeq] 的 [limit] 条，结果按 seq 升序。
  Future<List<LocalMessage>> pageLocal(
    String convId, {
    int? beforeSeq,
    int limit = 30,
  }) async {
    final db = await _database;
    final where = beforeSeq == null ? 'conv_id = ?' : 'conv_id = ? AND seq < ?';
    final args = beforeSeq == null ? [convId] : [convId, beforeSeq];
    // 已确认消息按 seq 倒序取最新，未确认（seq=0）的本地乐观消息排在最后；
    // 反转后得到「已确认按 seq 升序 + 未确认按创建时间升序」的时间线。
    final rows = await db.query(
      table,
      where: where,
      whereArgs: args,
      orderBy: 'CASE WHEN seq = 0 THEN 1 ELSE 0 END DESC, '
          'seq DESC, created_at DESC',
      limit: limit,
    );
    return rows
        .map(LocalMessage.fromMap)
        .toList()
        .reversed
        .toList(growable: false);
  }

  /// 重连后增量补拉：返回 seq > [afterSeq] 的最早 [limit] 条。
  Future<List<LocalMessage>> afterSeq(
    String convId,
    int afterSeq, {
    int limit = 100,
  }) async {
    final db = await _database;
    final rows = await db.query(
      table,
      where: 'conv_id = ? AND seq > ?',
      whereArgs: [convId, afterSeq],
      orderBy: 'seq ASC',
      limit: limit,
    );
    return rows.map(LocalMessage.fromMap).toList(growable: false);
  }

  Future<int> lastSeq(String convId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(seq), 0) AS seq FROM $table WHERE conv_id = ?',
      [convId],
    );
    return (rows.first['seq'] as int?) ?? 0;
  }

  Future<LocalMessage?> latest(String convId) async {
    final db = await _database;
    final rows = await db.query(
      table,
      where: 'conv_id = ?',
      whereArgs: [convId],
      orderBy: 'seq DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LocalMessage.fromMap(rows.first);
  }

  Future<int> countFailed() async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM $table WHERE status = ?',
      ['failed'],
    );
    return (rows.first['count'] as int?) ?? 0;
  }

  /// P2：清空单个会话记录，返回删除条数。
  Future<int> clearConversation(String convId) async {
    final db = await _database;
    return db.delete(table, where: 'conv_id = ?', whereArgs: [convId]);
  }
}
