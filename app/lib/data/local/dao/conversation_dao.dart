import 'package:sqflite/sqflite.dart';

import '../app_database.dart';
import '../models/local_models.dart';

/// 会话缓存 DAO：列表排序、未读统计、最后一条消息摘要。
class ConversationDao {
  ConversationDao([AppDatabase? database])
    : _db = database ?? AppDatabase.instance;

  final AppDatabase _db;
  static const String table = 'conversations_local';

  Future<Database> get _database => _db.database;

  Future<void> upsert(LocalConversation conversation) async {
    final db = await _database;
    await db.insert(
      table,
      conversation.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertAll(List<LocalConversation> conversations) async {
    if (conversations.isEmpty) return;
    final db = await _database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final conversation in conversations) {
        batch.insert(
          table,
          conversation.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<LocalConversation>> list({String? type, int limit = 100}) async {
    final db = await _database;
    final where = type == null ? null : 'type = ?';
    final rows = await db.query(
      table,
      where: where,
      whereArgs: type == null ? null : [type],
      orderBy: 'last_msg_at DESC, created_at DESC',
      limit: limit,
    );
    return rows.map(LocalConversation.fromMap).toList(growable: false);
  }

  Future<LocalConversation?> byId(String id) async {
    final db = await _database;
    final rows = await db.query(
      table,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LocalConversation.fromMap(rows.first);
  }

  Future<void> updateLastMessage({
    required String convId,
    required String preview,
    required int lastMsgAt,
    required int lastSeq,
  }) async {
    final db = await _database;
    await db.update(
      table,
      {
        'last_msg_preview': preview,
        'last_msg_at': lastMsgAt,
        'last_seq': lastSeq,
      },
      where: 'id = ?',
      whereArgs: [convId],
    );
  }

  Future<void> setUnread(String convId, int unread) async {
    final db = await _database;
    await db.update(
      table,
      {'unread': unread < 0 ? 0 : unread},
      where: 'id = ?',
      whereArgs: [convId],
    );
  }

  Future<void> incrementUnread(String convId) async {
    final db = await _database;
    await db.rawUpdate(
      'UPDATE $table SET unread = unread + 1 WHERE id = ?',
      [convId],
    );
  }

  Future<void> clearUnread(String convId) => setUnread(convId, 0);

  Future<int> totalUnread() async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(unread), 0) AS total FROM $table',
    );
    return (rows.first['total'] as int?) ?? 0;
  }
}
