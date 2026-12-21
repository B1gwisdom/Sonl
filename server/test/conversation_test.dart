import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'package:sonl_server/app.dart';
import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/schema.dart';

void main() {
  const config = ServerConfig(
    dbPath: ':memory:',
    jwtSecret: 'test-secret',
    jwtTtl: Duration(days: 7),
  );

  late Database db;
  late SonlApp app;

  setUp(() {
    db = sqlite3.openInMemory();
    initSchema(db);
    app = SonlApp(config: config, db: db);
  });

  tearDown(() async {
    await app.dispose();
    db.close();
  });

  Future<(int, Map<String, dynamic>)> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final response = await app.handler(Request(
      method,
      Uri.parse('http://localhost:8080$path'),
      headers: {
        if (body != null) 'content-type': 'application/json',
        if (token != null) 'authorization': 'Bearer $token',
      },
      body: body == null ? null : jsonEncode(body),
    ));
    final decoded = jsonDecode(await response.readAsString());
    return (response.statusCode, decoded as Map<String, dynamic>);
  }

  Future<({String token, String userId})> register(String username) async {
    final (status, body) = await call(
      'POST',
      '/api/auth/register',
      body: {
        'username': username,
        'password': '123456',
        'nickname': '用户$username',
      },
    );
    expect(status, 200, reason: jsonEncode(body));
    final data = body['data'] as Map<String, dynamic>;
    return (
      token: data['token'] as String,
      userId: (data['user'] as Map<String, dynamic>)['id'] as String,
    );
  }

  void addFriendship(String a, String b) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final pair in [
      [a, b],
      [b, a],
    ]) {
      db.execute(
        'INSERT INTO friendships (user_id, friend_id, created_at) VALUES (?, ?, ?)',
        [pair[0], pair[1], now],
      );
    }
  }

  String newConversation(String a, String b) {
    addFriendship(a, b);
    return app.conversationService.ensureSingleConversation(
      creatorId: a,
      peerId: b,
    );
  }

  void sendText(String senderId, String convId, String clientId, String text) {
    app.messageService.sendMessage(
      senderId: senderId,
      clientMsgId: clientId,
      convId: convId,
      type: 'text',
      content: text,
    );
  }

  Future<(int, Map<String, dynamic>)> getMessages(
    String convId,
    String token, {
    String query = '',
  }) {
    return call(
      'GET',
      '/api/conversations/$convId/messages$query',
      token: token,
    );
  }

  group('A3 会话与消息 REST', () {
    test('未带 Token 访问会话与消息接口 → 401 AUTH_INVALID', () async {
      final (s1, b1) = await call('GET', '/api/conversations');
      expect(s1, 401);
      expect(b1['code'], 'AUTH_INVALID');
      final (s2, b2) =
          await call('GET', '/api/conversations/conv_x/messages');
      expect(s2, 401);
      expect(b2['code'], 'AUTH_INVALID');
    });

    test('会话列表字段完整：peer/members/lastMessage/lastSeq/unread/lastMsgAt', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final convId = newConversation(alice.userId, bob.userId);
      sendText(alice.userId, convId, 'c1', '一');
      sendText(alice.userId, convId, 'c2', '二');
      sendText(bob.userId, convId, 'c3', '三');

      final (status, body) =
          await call('GET', '/api/conversations', token: alice.token);
      expect(status, 200);
      final list = body['data'] as List<dynamic>;
      expect(list.length, 1);
      final conv = list.first as Map<String, dynamic>;
      expect(conv['id'], convId);
      expect(conv['type'], 'single');
      expect(conv['name'], isNull);
      expect(conv['avatar'], isNull);
      expect(conv['ownerId'], isNull);
      expect(conv['memberIds'], containsAll([alice.userId, bob.userId]));
      expect((conv['members'] as List).length, 2);
      expect((conv['peer'] as Map)['id'], bob.userId);
      expect((conv['peer'] as Map)['online'], false);
      final last = conv['lastMessage'] as Map<String, dynamic>;
      expect(last['seq'], 3);
      expect(last['content'], '三');
      expect(last['senderId'], bob.userId);
      expect(conv['lastSeq'], 3);
      expect(conv['unread'], 1);
      expect(conv['lastMsgAt'], last['createdAt']);
      expect(conv['createdAt'], isA<int>());

      final (_, bobBody) =
          await call('GET', '/api/conversations', token: bob.token);
      final bobConv =
          (bobBody['data'] as List).first as Map<String, dynamic>;
      expect((bobConv['peer'] as Map)['id'], alice.userId);
      expect(bobConv['unread'], 2);
    });

    test('无消息会话 lastMsgAt=createdAt；列表按 lastMsgAt 倒序', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final convBob = newConversation(alice.userId, bob.userId);
      final convCarol = newConversation(alice.userId, carol.userId);

      var (_, body) =
          await call('GET', '/api/conversations', token: alice.token);
      var list = body['data'] as List<dynamic>;
      expect(list.length, 2);
      final carolItem = list
          .cast<Map<String, dynamic>>()
          .firstWhere((c) => c['id'] == convCarol);
      expect(carolItem['lastMessage'], isNull);
      expect(carolItem['lastSeq'], 0);
      expect(carolItem['unread'], 0);
      expect(carolItem['lastMsgAt'], carolItem['createdAt']);

      db.execute(
        'UPDATE conversations SET last_msg_at = ? WHERE id = ?',
        [1000, convBob],
      );
      db.execute(
        'UPDATE conversations SET last_msg_at = ? WHERE id = ?',
        [2000, convCarol],
      );
      (_, body) = await call('GET', '/api/conversations', token: alice.token);
      list = body['data'] as List<dynamic>;
      expect(
        list.cast<Map<String, dynamic>>().map((c) => c['id']),
        [convCarol, convBob],
      );

      sendText(alice.userId, convBob, 'c1', '新消息');
      (_, body) = await call('GET', '/api/conversations', token: alice.token);
      list = body['data'] as List<dynamic>;
      final ordered = list.cast<Map<String, dynamic>>();
      expect(ordered.first['id'], convBob);
      expect(ordered.first['lastSeq'], 1);
      expect((ordered.first['lastMessage'] as Map)['content'], '新消息');
    });

    test('消息分页：默认/limit/beforeSeq/afterSeq 均按 seq 升序返回', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final convId = newConversation(alice.userId, bob.userId);
      for (var i = 1; i <= 5; i++) {
        sendText(
          i.isOdd ? alice.userId : bob.userId,
          convId,
          'c$i',
          'm$i',
        );
      }

      Future<List<int>> seqs(String query) async {
        final (status, body) =
            await getMessages(convId, alice.token, query: query);
        expect(status, 200, reason: jsonEncode(body));
        return (body['data'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map((m) => m['seq'] as int)
            .toList();
      }

      expect(await seqs(''), [1, 2, 3, 4, 5]);
      expect(await seqs('?limit=2'), [4, 5]);
      expect(await seqs('?beforeSeq=4&limit=2'), [2, 3]);
      expect(await seqs('?beforeSeq=2'), [1]);
      expect(await seqs('?beforeSeq=1'), <int>[]);
      expect(await seqs('?afterSeq=2&limit=2'), [3, 4]);
      expect(await seqs('?afterSeq=4'), [5]);
      expect(await seqs('?afterSeq=5'), <int>[]);

      final (_, sampleBody) =
          await getMessages(convId, alice.token, query: '?limit=1');
      final message =
          (sampleBody['data'] as List).first as Map<String, dynamic>;
      expect(message.keys.toSet(), {
        'id',
        'convId',
        'senderId',
        'seq',
        'type',
        'content',
        'clientMsgId',
        'createdAt',
      });
      expect(message['id'], startsWith('msg_'));
      expect(message['convId'], convId);
      expect(message['type'], 'text');
      expect(message['content'], 'm5');
      expect(message['clientMsgId'], 'c5');
    });

    test('非法分页参数 → 400 VALIDATION_ERROR', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final convId = newConversation(alice.userId, bob.userId);
      final queries = [
        '?beforeSeq=1&afterSeq=1',
        '?limit=0',
        '?limit=101',
        '?limit=abc',
        '?limit=',
        '?beforeSeq=-1',
        '?afterSeq=-1',
        '?beforeSeq=x',
        '?afterSeq=1.5',
      ];
      for (final query in queries) {
        final (status, body) =
            await getMessages(convId, alice.token, query: query);
        expect(status, 400, reason: '$query -> ${jsonEncode(body)}');
        expect(body['code'], 'VALIDATION_ERROR', reason: query);
      }
    });

    test('权限：非成员 403、会话不存在 404、非成员列表为空', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final convId = newConversation(alice.userId, bob.userId);

      final (s1, b1) = await getMessages(convId, carol.token);
      expect(s1, 403);
      expect(b1['code'], 'FORBIDDEN');

      final (s2, b2) =
          await getMessages('conv_missing', alice.token);
      expect(s2, 404);
      expect(b2['code'], 'NOT_FOUND');

      final (s3, b3) =
          await call('GET', '/api/conversations', token: carol.token);
      expect(s3, 200);
      expect(b3['data'], isEmpty);
    });

    test('离线期间消息可由 afterSeq 增量补齐且不重复', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final convId = newConversation(alice.userId, bob.userId);
      sendText(alice.userId, convId, 'off-1', '离线消息 1');
      sendText(alice.userId, convId, 'off-2', '离线消息 2');

      final (_, b1) =
          await getMessages(convId, bob.token, query: '?afterSeq=0');
      final list1 = (b1['data'] as List).cast<Map<String, dynamic>>();
      expect(list1.map((m) => m['seq']), [1, 2]);
      final lastSeq = list1.last['seq'] as int;

      sendText(alice.userId, convId, 'off-3', '离线消息 3');
      final (_, b2) = await getMessages(
        convId,
        bob.token,
        query: '?afterSeq=$lastSeq',
      );
      final list2 = (b2['data'] as List).cast<Map<String, dynamic>>();
      expect(list2.map((m) => m['seq']), [3]);
      expect(list2.single['content'], '离线消息 3');

      final (_, b3) = await getMessages(
        convId,
        bob.token,
        query: '?afterSeq=3',
      );
      expect(b3['data'], isEmpty);
    });
  });
}
