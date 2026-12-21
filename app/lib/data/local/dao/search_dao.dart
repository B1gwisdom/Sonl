import 'package:sqflite/sqflite.dart';

import '../app_database.dart';
import '../models/local_models.dart';

/// 全局/会话内搜索 DAO。
///
/// 1 万条以内用 LIKE + 索引即可满足 500ms 目标；关键字做转义，防止
/// `%` / `_` 被当作通配符。结果按时间倒序，并区分消息/联系人/群聊。
class SearchDao {
  SearchDao([AppDatabase? database]) : _db = database ?? AppDatabase.instance;

  final AppDatabase _db;

  Future<Database> get _database => _db.database;

  static String _escapeLike(String keyword) => keyword
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');

  Future<void> upsertContacts(List<LocalContact> contacts) async {
    if (contacts.isEmpty) return;
    final db = await _database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final contact in contacts) {
        batch.insert(
          'contacts_local',
          contact.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// 会话内搜索：只搜消息，点击结果可定位到具体 msgId。
  Future<List<SearchHit>> searchMessages(
    String keyword, {
    required String convId,
    int limit = 100,
  }) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return const [];
    final db = await _database;
    final pattern = '%${_escapeLike(trimmed)}%';
    final rows = await db.rawQuery(
      '''
      SELECT m.client_msg_id, m.id, m.conv_id, m.content, m.created_at,
             c.name AS conv_name
      FROM messages_local m
      LEFT JOIN conversations_local c ON c.id = m.conv_id
      WHERE m.conv_id = ? AND m.content LIKE ? ESCAPE '\\'
      ORDER BY m.created_at DESC
      LIMIT ?
      ''',
      [convId, pattern, limit],
    );
    return rows
        .map((row) {
          final convName = row['conv_name'] as String? ?? '会话';
          return SearchHit(
            kind: SearchHitKind.message,
            title: convName,
            snippet: row['content'] as String? ?? '',
            convId: row['conv_id'] as String?,
            messageId:
                (row['id'] as String?) ?? row['client_msg_id'] as String?,
            refId: row['client_msg_id'] as String?,
            createdAt: (row['created_at'] as int?) ?? 0,
          );
        })
        .toList(growable: false);
  }

  /// 全局搜索：消息 + 联系人 + 群聊，分组由 UI 按 [SearchHit.kind] 完成。
  Future<List<SearchHit>> search(
    String keyword, {
    int limitPerGroup = 50,
  }) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return const [];
    final db = await _database;
    final pattern = '%${_escapeLike(trimmed)}%';

    final messageRows = await db.rawQuery(
      '''
      SELECT m.client_msg_id, m.id, m.conv_id, m.content, m.created_at,
             c.name AS conv_name, c.type AS conv_type
      FROM messages_local m
      LEFT JOIN conversations_local c ON c.id = m.conv_id
      WHERE m.content LIKE ? ESCAPE '\\'
      ORDER BY m.created_at DESC
      LIMIT ?
      ''',
      [pattern, limitPerGroup],
    );
    final contactRows = await db.rawQuery(
      '''
      SELECT id, username, nickname, avatar
      FROM contacts_local
      WHERE username LIKE ? ESCAPE '\\' OR nickname LIKE ? ESCAPE '\\'
      ORDER BY is_friend DESC, nickname ASC
      LIMIT ?
      ''',
      [pattern, pattern, limitPerGroup],
    );
    final groupRows = await db.rawQuery(
      '''
      SELECT id, name, last_msg_at
      FROM conversations_local
      WHERE type = 'group' AND name LIKE ? ESCAPE '\\'
      ORDER BY last_msg_at DESC
      LIMIT ?
      ''',
      [pattern, limitPerGroup],
    );

    final hits = <SearchHit>[];
    for (final row in messageRows) {
      final convName =
          row['conv_name'] as String? ??
          (row['conv_type'] == 'group' ? '群聊' : '会话');
      hits.add(
        SearchHit(
          kind: SearchHitKind.message,
          title: convName,
          snippet: row['content'] as String? ?? '',
          convId: row['conv_id'] as String?,
          messageId: (row['id'] as String?) ?? row['client_msg_id'] as String?,
          refId: row['client_msg_id'] as String?,
          createdAt: (row['created_at'] as int?) ?? 0,
        ),
      );
    }
    for (final row in contactRows) {
      final nickname = row['nickname'] as String? ?? '';
      final username = row['username'] as String? ?? '';
      hits.add(
        SearchHit(
          kind: SearchHitKind.contact,
          title: nickname.isEmpty ? username : nickname,
          snippet: '@$username',
          refId: row['id'] as String?,
        ),
      );
    }
    for (final row in groupRows) {
      hits.add(
        SearchHit(
          kind: SearchHitKind.group,
          title: row['name'] as String? ?? '群聊',
          snippet: '群聊',
          convId: row['id'] as String?,
          refId: row['id'] as String?,
          createdAt: (row['last_msg_at'] as int?) ?? 0,
        ),
      );
    }
    return hits;
  }
}
