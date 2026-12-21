import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/schema.dart';
import 'package:sonl_server/http/api_exception.dart';
import 'package:sonl_server/models/user.dart';
import 'package:sonl_server/services/auth_service.dart';
import 'package:sonl_server/services/conversation_service.dart';
import 'package:sonl_server/services/message_service.dart';

void main() {
  const config = ServerConfig(
    dbPath: ':memory:',
    jwtSecret: 'test-secret',
    jwtTtl: Duration(days: 7),
  );

  late Database db;
  late AuthService authService;
  late ConversationService conversationService;
  late MessageService messageService;

  setUp(() {
    db = sqlite3.openInMemory();
    initSchema(db);
    authService = AuthService(db: db, config: config);
    conversationService = ConversationService(db: db, authService: authService);
    messageService = MessageService(
      db: db,
      conversationService: conversationService,
    );
  });

  tearDown(() {
    db.close();
  });

  User register(String username, {String nickname = '测试用户'}) {
    return authService
        .register(username: username, password: '123456', nickname: nickname)
        .user;
  }

  void addFriendship(String a, String b) {
    final now = DateTime.now().millisecondsSinceEpoch;
    db.execute(
      'INSERT INTO friendships (user_id, friend_id, created_at) VALUES (?, ?, ?)',
      [a, b, now],
    );
    db.execute(
      'INSERT INTO friendships (user_id, friend_id, created_at) VALUES (?, ?, ?)',
      [b, a, now],
    );
  }

  ({User alice, User bob, String convId}) setupSingle({bool friends = true}) {
    final alice = register('alice');
    final bob = register('bob');
    if (friends) addFriendship(alice.id, bob.id);
    final convId = conversationService.ensureSingleConversation(
      creatorId: alice.id,
      peerId: bob.id,
    );
    return (alice: alice, bob: bob, convId: convId);
  }

  group('A3 MessageService', () {
    test('同会话 seq 从 1 单调递增并更新 last_msg_at', () {
      final env = setupSingle();

      final first = messageService.sendMessage(
        senderId: env.alice.id,
        clientMsgId: 'c-1',
        convId: env.convId,
        type: 'text',
        content: '你好',
      );
      final second = messageService.sendMessage(
        senderId: env.bob.id,
        clientMsgId: 'c-2',
        convId: env.convId,
        type: 'text',
        content: ' 你也好 ',
      );

      expect(first.message.seq, 1);
      expect(first.message.id, startsWith('msg_'));
      expect(first.message.convId, env.convId);
      expect(first.message.senderId, env.alice.id);
      expect(first.recipientIds, [env.bob.id]);
      expect(first.duplicate, isFalse);
      expect(first.ackData(), {
        'clientMsgId': 'c-1',
        'msgId': first.message.id,
        'convId': env.convId,
        'seq': 1,
        'createdAt': first.message.createdAt,
      });

      expect(second.message.seq, 2);
      expect(second.message.content, '你也好');
      expect(second.recipientIds, [env.alice.id]);

      final rows = db.select(
        'SELECT seq, sender_id, content FROM messages WHERE conv_id = ? ORDER BY seq',
        [env.convId],
      );
      expect(rows.length, 2);
      expect(rows.map((r) => r['seq']), [1, 2]);
      final conv = db.select(
        'SELECT last_msg_at FROM conversations WHERE id = ?',
        [env.convId],
      ).first;
      expect(conv['last_msg_at'], second.message.createdAt);
    });

    test('同发送者同会话重复 clientMsgId：复用已有消息，不新增不分配新 seq 不重复推送', () {
      final env = setupSingle();
      final first = messageService.sendMessage(
        senderId: env.alice.id,
        clientMsgId: 'dup-1',
        convId: env.convId,
        type: 'text',
        content: '第一条',
      );

      final again = messageService.sendMessage(
        senderId: env.alice.id,
        clientMsgId: 'dup-1',
        convId: env.convId,
        type: 'text',
        content: '改过的内容',
      );

      expect(again.duplicate, isTrue);
      expect(again.recipientIds, isEmpty);
      expect(again.message.id, first.message.id);
      expect(again.message.seq, 1);
      expect(again.message.content, '第一条');
      expect(again.ackData(), first.ackData());

      final count = db.select(
        'SELECT COUNT(*) AS cnt FROM messages WHERE conv_id = ?',
        [env.convId],
      ).first['cnt'];
      expect(count, 1);
    });

    test('同 clientMsgId 不同发送者或不同会话 → VALIDATION_ERROR', () {
      final env = setupSingle();
      messageService.sendMessage(
        senderId: env.alice.id,
        clientMsgId: 'shared-1',
        convId: env.convId,
        type: 'text',
        content: 'first',
      );

      expect(
        () => messageService.sendMessage(
          senderId: env.bob.id,
          clientMsgId: 'shared-1',
          convId: env.convId,
          type: 'text',
          content: 'from bob',
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'VALIDATION_ERROR')
              .having((e) => e.status, 'status', 400),
        ),
      );

      final carol = register('carol');
      addFriendship(env.alice.id, carol.id);
      final conv2 = conversationService.ensureSingleConversation(
        creatorId: env.alice.id,
        peerId: carol.id,
      );
      expect(
        () => messageService.sendMessage(
          senderId: env.alice.id,
          clientMsgId: 'shared-1',
          convId: conv2,
          type: 'text',
          content: 'other conv',
        ),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION_ERROR'),
        ),
      );
    });

    test('参数校验：clientMsgId/type/content 不合法 → VALIDATION_ERROR', () {
      final env = setupSingle();
      final invalid = <Map<String, Object?>>[
        {'clientMsgId': '', 'type': 'text', 'content': 'hi'},
        {'clientMsgId': '   ', 'type': 'text', 'content': 'hi'},
        {'clientMsgId': 'c', 'type': 'image', 'content': 'hi'},
        {'clientMsgId': 'c', 'type': 'system', 'content': 'hi'},
        {'clientMsgId': 'c', 'type': '', 'content': 'hi'},
        {'clientMsgId': 'c', 'type': 'text', 'content': '   '},
        {'clientMsgId': 'c', 'type': 'text', 'content': 123},
        {
          'clientMsgId': 'c',
          'type': 'text',
          'content': List.filled(2001, '字').join(),
        },
      ];
      for (final input in invalid) {
        expect(
          () => messageService.sendMessage(
            senderId: env.alice.id,
            clientMsgId: input['clientMsgId'],
            convId: env.convId,
            type: input['type'],
            content: input['content'],
          ),
          throwsA(
            isA<ApiException>()
                .having((e) => e.code, 'code', 'VALIDATION_ERROR')
                .having((e) => e.status, 'status', 400),
          ),
          reason: '应拒绝：$input',
        );
      }
    });

    test('会话不存在 404，非成员发送 403', () {
      final env = setupSingle();
      final carol = register('carol');

      expect(
        () => messageService.sendMessage(
          senderId: env.alice.id,
          clientMsgId: 'c-1',
          convId: 'conv_not_exist',
          type: 'text',
          content: 'hi',
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'NOT_FOUND')
              .having((e) => e.status, 'status', 404),
        ),
      );
      expect(
        () => messageService.sendMessage(
          senderId: carol.id,
          clientMsgId: 'c-2',
          convId: env.convId,
          type: 'text',
          content: 'hi',
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'FORBIDDEN')
              .having((e) => e.status, 'status', 403),
        ),
      );
    });

    test('单聊双方已不是好友 → FORBIDDEN（对方已不是你的好友）', () {
      final env = setupSingle();
      db.execute(
        'DELETE FROM friendships WHERE (user_id = ? AND friend_id = ?) '
        'OR (user_id = ? AND friend_id = ?)',
        [env.alice.id, env.bob.id, env.bob.id, env.alice.id],
      );

      expect(
        () => messageService.sendMessage(
          senderId: env.alice.id,
          clientMsgId: 'c-1',
          convId: env.convId,
          type: 'text',
          content: '还在吗',
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'FORBIDDEN')
              .having((e) => e.message, 'message', '对方已不是你的好友')
              .having((e) => e.status, 'status', 403),
        ),
      );
    });
  });
}
