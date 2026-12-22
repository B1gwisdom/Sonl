import 'package:sqlite3/sqlite3.dart';

import '../utils/ids.dart';

/// 在已有事务内插入单聊会话及双方成员行（不自行开启 / 提交事务），返回会话 ID。
String insertSingleConversationRows(
  Database db, {
  required String creatorId,
  required String peerId,
  int? now,
}) {
  final ts = now ?? DateTime.now().millisecondsSinceEpoch;
  final convId = generateId('conv_');
  db.execute(
    'INSERT INTO conversations '
    '(id, type, name, avatar, owner_id, last_msg_at, created_at) '
    "VALUES (?, 'single', NULL, NULL, NULL, NULL, ?)",
    [convId, ts],
  );
  for (final userId in [creatorId, peerId]) {
    db.execute(
      'INSERT INTO conversation_members '
      '(conv_id, user_id, role, joined_at, last_read_seq) '
      "VALUES (?, ?, 'member', ?, 0)",
      [convId, userId, ts],
    );
  }
  return convId;
}
