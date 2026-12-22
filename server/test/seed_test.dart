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

  group('D3 seed（3 账号 + 3 单聊 + 1 群 + 50 条历史）', () {
    test('首次生成：3 账号、三人互为好友、1 群 + 3 单聊、共 50 条消息', () {
      final result = seedDemoData(db, config);
      expect(result.users.keys, containsAll(['demo1', 'demo2', 'demo3']));
      expect(result.users.length, 3);
      expect(result.demo1Demo2ConversationId, startsWith('conv_'));
      expect(result.groupConversationId, startsWith('conv_'));
      expect(result.singleConversationIds.length, 3);
      expect(result.historyMessageCount, 50);
      expect(result.insertedMessageCount, 50);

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

      final demo1Id = result.users['demo1']!.id;
      final demo2Id = result.users['demo2']!.id;
      final demo3Id = result.users['demo3']!.id;
      final friendships = db.select(
        'SELECT user_id, friend_id FROM friendships',
      );
      expect(friendships.length, 6);
      expect(
        friendships.map((r) => '${r['user_id']}->${r['friend_id']}').toSet(),
        {
          '$demo1Id->$demo2Id',
          '$demo2Id->$demo1Id',
          '$demo1Id->$demo3Id',
          '$demo3Id->$demo1Id',
          '$demo2Id->$demo3Id',
          '$demo3Id->$demo2Id',
        },
      );

      final conversations = db.select(
        'SELECT id, type, name, owner_id FROM conversations',
      );
      expect(conversations.length, 4);
      final group = conversations
          .cast<Map<String, Object?>>()
          .firstWhere((c) => c['type'] == 'group');
      expect(group['id'], result.groupConversationId);
      expect(group['name'], isNotNull);
      expect(group['owner_id'], demo1Id);
      final groupMembers = db.select(
        'SELECT user_id, role FROM conversation_members WHERE conv_id = ?',
        [result.groupConversationId],
      );
      expect(
        groupMembers.map((r) => r['user_id']).toSet(),
        {demo1Id, demo2Id, demo3Id},
      );
      expect(
        groupMembers
            .cast<Map<String, Object?>>()
            .firstWhere((r) => r['user_id'] == demo1Id)['role'],
        'owner',
      );

      final groupMsgCount = db.select(
        'SELECT COUNT(*) AS cnt FROM messages WHERE conv_id = ?',
        [result.groupConversationId],
      ).first['cnt'];
      expect(groupMsgCount, 20);
      for (final convId in result.singleConversationIds.values) {
        final count = db.select(
          'SELECT COUNT(*) AS cnt FROM messages WHERE conv_id = ?',
          [convId],
        ).first['cnt'];
        expect(count, 10);
        final seqs = db.select(
          'SELECT seq FROM messages WHERE conv_id = ? ORDER BY seq ASC',
          [convId],
        );
        expect(
          seqs.map((r) => r['seq']).toList(),
          List.generate(10, (i) => i + 1),
        );
      }
      final total =
          db.select('SELECT COUNT(*) AS cnt FROM messages').first['cnt'];
      expect(total, 50);
    });

    test('重复执行幂等：不新增账号/好友/会话/消息，ID 保持不变', () {
      final first = seedDemoData(db, config);
      final second = seedDemoData(db, config);

      expect(second.demo1Demo2ConversationId, first.demo1Demo2ConversationId);
      expect(second.groupConversationId, first.groupConversationId);
      expect(second.singleConversationIds, first.singleConversationIds);
      expect(second.insertedMessageCount, 0);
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
        6,
      );
      expect(
        db.select('SELECT COUNT(*) AS cnt FROM conversations').first['cnt'],
        4,
      );
      expect(
        db
            .select('SELECT COUNT(*) AS cnt FROM conversation_members')
            .first['cnt'],
        9,
      );
      expect(
        db.select('SELECT COUNT(*) AS cnt FROM messages').first['cnt'],
        50,
      );
    });

    test('扩容：传入更大 historyMessageCount 只补充新增消息', () {
      final first = seedDemoData(db, config);
      final expanded = seedDemoData(db, config, historyMessageCount: 60);
      expect(expanded.insertedMessageCount, 10);
      expect(expanded.historyMessageCount, 60);
      expect(expanded.demo1Demo2ConversationId, first.demo1Demo2ConversationId);
      expect(
        db.select('SELECT COUNT(*) AS cnt FROM messages').first['cnt'],
        60,
      );
      final groupMsgCount = db.select(
        'SELECT COUNT(*) AS cnt FROM messages WHERE conv_id = ?',
        [first.groupConversationId],
      ).first['cnt'];
      expect(groupMsgCount, 24);
      final clientIds = db.select('SELECT client_msg_id FROM messages');
      expect(
        clientIds.map((r) => r['client_msg_id'] as String).toSet().length,
        60,
      );
      // 已有消息的 seq 保持连续不重复。
      final seqRows = db.select(
        'SELECT seq FROM messages WHERE conv_id = ? ORDER BY seq ASC',
        [first.demo1Demo2ConversationId],
      );
      expect(
        seqRows.map((r) => r['seq']).toList(),
        List.generate(12, (i) => i + 1),
      );
    });

    test('demo1 会话列表可见 2 个单聊 + 1 个群，均带最后消息', () {
      final result = seedDemoData(db, config);
      final authService = AuthService(db: db, config: config);
      final conversationService = ConversationService(
        db: db,
        authService: authService,
      );
      final demo1Id = result.users['demo1']!.id;
      final demo2Id = result.users['demo2']!.id;

      final list = conversationService.listConversations(demo1Id);
      expect(list.length, 3);
      expect(list.where((c) => c.type == 'group').length, 1);
      expect(list.where((c) => c.type == 'single').length, 2);
      for (final conv in list) {
        expect(conv.lastMessage, isNotNull);
        expect(conv.lastSeq, greaterThan(0));
        expect(conv.lastMsgAt, conv.lastMessage!.createdAt);
      }
      final single12 = list.firstWhere(
        (c) => c.id == result.demo1Demo2ConversationId,
      );
      expect(single12.peer?.id, demo2Id);
      expect(single12.lastSeq, 10);
      expect(single12.unread, 5); // 交替发送，demo1 收到 demo2 的 5 条
      expect(
        conversationService.areFriends(demo1Id, demo2Id),
        isTrue,
      );
      expect(
        conversationService.areFriends(demo1Id, result.users['demo3']!.id),
        isTrue,
      );
    });
  });
}
