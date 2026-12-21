import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/schema.dart';
import 'package:sonl_server/db/seed.dart';
import 'package:sonl_server/services/auth_service.dart';
import 'package:sonl_server/services/conversation_service.dart';

void main() {
  const config = ServerConfig(
    dbPath: ':memory:',
    jwtSecret: 'test-secret',
    jwtTtl: Duration(days: 7),
  );

  late Database db;

  setUp(() {
    db = sqlite3.openInMemory();
    initSchema(db);
  });

  tearDown(() {
    db.close();
  });

  group('A3 最小 seed', () {
    test('首次生成 3 个账号、demo1↔demo2 好友与单聊会话，且可登录', () {
      final result = seedDemoData(db, config);
      expect(result.users.keys, containsAll(['demo1', 'demo2', 'demo3']));
      expect(result.users.length, 3);
      expect(result.demo1Demo2ConversationId, startsWith('conv_'));

      final userRows = db.select(
        'SELECT username, password_hash, salt FROM users ORDER BY username',
      );
      expect(userRows.map((r) => r['username']), ['demo1', 'demo2', 'demo3']);
      for (final row in userRows) {
        expect(row['password_hash'], isNot('123456'));
        expect((row['password_hash'] as String).length, 64);
        expect((row['salt'] as String).length, 32);
      }

      final authService = AuthService(db: db, config: config);
      for (final username in ['demo1', 'demo2', 'demo3']) {
        final login = authService.login(username: username, password: '123456');
        expect(login.user.username, username);
        expect(login.token, isNotEmpty);
      }

      final friendships = db.select(
        'SELECT user_id, friend_id FROM friendships',
      );
      final demo1Id = result.users['demo1']!.id;
      final demo2Id = result.users['demo2']!.id;
      expect(friendships.length, 2);
      expect(
        friendships.map((r) => '${r['user_id']}->${r['friend_id']}').toSet(),
        {'$demo1Id->$demo2Id', '$demo2Id->$demo1Id'},
      );

      final conversations = db.select('SELECT id, type FROM conversations');
      expect(conversations.length, 1);
      expect(conversations.first['id'], result.demo1Demo2ConversationId);
      expect(conversations.first['type'], 'single');
      final members = db.select(
        'SELECT user_id FROM conversation_members WHERE conv_id = ?',
        [result.demo1Demo2ConversationId],
      );
      expect(
        members.map((r) => r['user_id']).toSet(),
        {demo1Id, demo2Id},
      );
    });

    test('重复执行幂等：不新增账号/好友/会话，ID 保持不变', () {
      final first = seedDemoData(db, config);
      final second = seedDemoData(db, config);

      expect(second.demo1Demo2ConversationId, first.demo1Demo2ConversationId);
      expect(
        second.users.map((k, v) => MapEntry(k, v.id)),
        first.users.map((k, v) => MapEntry(k, v.id)),
      );
      expect(
        db.select('SELECT COUNT(*) AS cnt FROM users').first['cnt'],
        3,
      );
      expect(
        db.select('SELECT COUNT(*) AS cnt FROM friendships').first['cnt'],
        2,
      );
      expect(
        db.select('SELECT COUNT(*) AS cnt FROM conversations').first['cnt'],
        1,
      );
      expect(
        db.select('SELECT COUNT(*) AS cnt FROM conversation_members').first['cnt'],
        2,
      );
    });

    test('demo1 会话列表可见与 demo2 的单聊，未读/最后消息为空态', () {
      final result = seedDemoData(db, config);
      final authService = AuthService(db: db, config: config);
      final conversationService = ConversationService(
        db: db,
        authService: authService,
      );
      final demo1Id = result.users['demo1']!.id;
      final demo2Id = result.users['demo2']!.id;

      final list = conversationService.listConversations(demo1Id);
      expect(list.length, 1);
      expect(list.first.id, result.demo1Demo2ConversationId);
      expect(list.first.peer?.id, demo2Id);
      expect(list.first.lastMessage, isNull);
      expect(list.first.lastSeq, 0);
      expect(list.first.unread, 0);
      expect(list.first.lastMsgAt, list.first.createdAt);
      expect(
        conversationService.areFriends(demo1Id, demo2Id),
        isTrue,
      );
    });
  });
}
