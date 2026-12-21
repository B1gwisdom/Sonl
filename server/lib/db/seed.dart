import 'package:sqlite3/sqlite3.dart';

import '../config.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/conversation_service.dart';
import 'schema.dart';

/// 最小演示种子数据结果（docs/protocol.md §7）。
class SeedResult {
  const SeedResult({
    required this.users,
    required this.demo1Demo2ConversationId,
  });

  final Map<String, User> users;
  final String demo1Demo2ConversationId;
}

/// 幂等写入 D2 最小 seed：
/// `demo1` / `demo2` / `demo3`（口令 `123456`）+ `demo1` ↔ `demo2` 好友与单聊会话。
SeedResult seedDemoData(Database db, ServerConfig config) {
  initSchema(db);
  final authService = AuthService(db: db, config: config);
  final conversationService = ConversationService(
    db: db,
    authService: authService,
  );

  const accounts = [
    ('demo1', '云朵一号'),
    ('demo2', '云朵二号'),
    ('demo3', '云朵三号'),
  ];
  final users = <String, User>{};
  for (final (username, nickname) in accounts) {
    final existing = db.select(
      'SELECT id FROM users WHERE lower(username) = lower(?) LIMIT 1',
      [username],
    );
    if (existing.isEmpty) {
      final result = authService.register(
        username: username,
        password: '123456',
        nickname: nickname,
      );
      users[username] = result.user;
    } else {
      final user = authService.getUserById(existing.first['id'] as String);
      if (user != null) users[username] = user;
    }
  }

  final demo1 = users['demo1']!;
  final demo2 = users['demo2']!;
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final pair in [
    [demo1.id, demo2.id],
    [demo2.id, demo1.id],
  ]) {
    db.execute(
      'INSERT OR IGNORE INTO friendships (user_id, friend_id, created_at) '
      'VALUES (?, ?, ?)',
      [pair[0], pair[1], now],
    );
  }

  final conversationId = conversationService.ensureSingleConversation(
    creatorId: demo1.id,
    peerId: demo2.id,
  );
  return SeedResult(
    users: users,
    demo1Demo2ConversationId: conversationId,
  );
}
