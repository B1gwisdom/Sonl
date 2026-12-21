import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'package:sonl_server/app.dart';
import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/schema.dart';

import 'support/ws_test_client.dart';

void main() {
  const config = ServerConfig(
    dbPath: ':memory:',
    jwtSecret: 'test-secret',
    jwtTtl: Duration(days: 7),
  );

  late Database db;
  late SonlApp app;
  late HttpServer server;
  late int port;
  final clients = <WsTestClient>[];

  setUp(() async {
    db = sqlite3.openInMemory();
    initSchema(db);
    app = SonlApp(config: config, db: db);
    server = await shelf_io.serve(app.handler, '127.0.0.1', 0);
    port = server.port;
  });

  tearDown(() async {
    for (final client in clients) {
      await client.close();
    }
    clients.clear();
    await app.dispose();
    await server.close(force: true);
    db.close();
  });

  Future<({String token, String userId})> register(String username) async {
    final response = await app.handler(Request(
      'POST',
      Uri.parse('http://localhost:8080/api/auth/register'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'username': username,
        'password': '123456',
        'nickname': '用户$username',
      }),
    ));
    expect(response.statusCode, 200);
    final body =
        jsonDecode(await response.readAsString()) as Map<String, dynamic>;
    final data = body['data'] as Map<String, dynamic>;
    return (
      token: data['token'] as String,
      userId: (data['user'] as Map<String, dynamic>)['id'] as String,
    );
  }

  Future<WsTestClient> connectAuthed(String token) async {
    final client = await WsTestClient.connect(port);
    clients.add(client);
    client.send('auth', id: 'auth-1', d: {'token': token});
    final frame = await client.expectFrame('auth.ok');
    expect(frame['d']['userId'], isA<String>());
    return client;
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

  group('A3 WS msg.send', () {
    test('双端单聊：发送者收 msg.ack，对端收 msg.new，300ms 内到达且不推给自己', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final aliceClient = await connectAuthed(alice.token);
      final bobClient = await connectAuthed(bob.token);
      addFriendship(alice.userId, bob.userId);
      final convId = app.conversationService.ensureSingleConversation(
        creatorId: alice.userId,
        peerId: bob.userId,
      );

      final stopwatch = Stopwatch()..start();
      aliceClient.send('msg.send', id: 'send-1', d: {
        'clientMsgId': 'client-1',
        'convId': convId,
        'type': 'text',
        'content': '你好',
      });
      final ack = await aliceClient.expectFrame('msg.ack');
      final newFrame = await bobClient.expectFrame('msg.new');
      stopwatch.stop();
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(300),
        reason: '本机单聊端到端应 ≤300ms，实际 ${stopwatch.elapsedMilliseconds}ms',
      );

      expect(ack['id'], 'send-1');
      expect(ack['d']['clientMsgId'], 'client-1');
      expect(ack['d']['msgId'], startsWith('msg_'));
      expect(ack['d']['convId'], convId);
      expect(ack['d']['seq'], 1);
      expect(ack['d']['createdAt'], isA<int>());

      final message = newFrame['d']['message'] as Map<String, dynamic>;
      expect(message['id'], ack['d']['msgId']);
      expect(message['convId'], convId);
      expect(message['senderId'], alice.userId);
      expect(message['seq'], 1);
      expect(message['type'], 'text');
      expect(message['content'], '你好');
      expect(message['clientMsgId'], 'client-1');
      expect(message['createdAt'], ack['d']['createdAt']);

      // 发送者不会收到自己的 msg.new：bob 回复时，alice 下一帧应是对 bob 的 msg.new。
      bobClient.send('msg.send', id: 'send-2', d: {
        'clientMsgId': 'client-2',
        'convId': convId,
        'type': 'text',
        'content': '收到',
      });
      final ack2 = await bobClient.expectFrame('msg.ack');
      expect(ack2['d']['seq'], 2);
      final newFrame2 = await aliceClient.expectFrame('msg.new');
      final message2 = newFrame2['d']['message'] as Map<String, dynamic>;
      expect(message2['senderId'], bob.userId);
      expect(message2['content'], '收到');
      expect(message2['seq'], 2);

      final count = db.select(
        'SELECT COUNT(*) AS cnt FROM messages WHERE conv_id = ?',
        [convId],
      ).first['cnt'];
      expect(count, 2);
    });

    test('重复 clientMsgId：只重发 ack，不新增消息也不重复推 msg.new', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final aliceClient = await connectAuthed(alice.token);
      final bobClient = await connectAuthed(bob.token);
      addFriendship(alice.userId, bob.userId);
      final convId = app.conversationService.ensureSingleConversation(
        creatorId: alice.userId,
        peerId: bob.userId,
      );

      final payload = {
        'clientMsgId': 'dup-ws',
        'convId': convId,
        'type': 'text',
        'content': '只发一次',
      };
      aliceClient.send('msg.send', id: 's1', d: payload);
      final ack1 = await aliceClient.expectFrame('msg.ack');
      final new1 = await bobClient.expectFrame('msg.new');
      expect(new1['d']['message']['seq'], 1);

      aliceClient.send('msg.send', id: 's2', d: {
        ...payload,
        'content': '重发覆盖',
      });
      final ack2 = await aliceClient.expectFrame('msg.ack');
      expect(ack2['id'], 's2');
      expect(ack2['d']['msgId'], ack1['d']['msgId']);
      expect(ack2['d']['seq'], ack1['d']['seq']);
      expect(ack2['d']['createdAt'], ack1['d']['createdAt']);

      // 若重复推送了 msg.new，下一帧会先出现第二条；用新消息验证顺序。
      aliceClient.send('msg.send', id: 's3', d: {
        'clientMsgId': 'after-dup',
        'convId': convId,
        'type': 'text',
        'content': '第二条',
      });
      final ack3 = await aliceClient.expectFrame('msg.ack');
      expect(ack3['d']['seq'], 2);
      final new2 = await bobClient.expectFrame('msg.new');
      expect(new2['d']['message']['content'], '第二条');
      expect(new2['d']['message']['seq'], 2);

      final rows = db.select(
        'SELECT client_msg_id, content, seq FROM messages WHERE conv_id = ? ORDER BY seq',
        [convId],
      );
      expect(rows.length, 2);
      expect(rows.map((r) => r['client_msg_id']), ['dup-ws', 'after-dup']);
    });

    test('错误路径返回 err（带 refId）且连接保持可用', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final aliceClient = await connectAuthed(alice.token);
      await connectAuthed(bob.token);
      final carolClient = await connectAuthed(carol.token);
      addFriendship(alice.userId, bob.userId);
      final convId = app.conversationService.ensureSingleConversation(
        creatorId: alice.userId,
        peerId: bob.userId,
      );

      // 非成员
      carolClient.send('msg.send', id: 'c-1', d: {
        'clientMsgId': 'x-1',
        'convId': convId,
        'type': 'text',
        'content': '闯入',
      });
      final forbidden = await carolClient.expectFrame('err');
      expect(forbidden['d']['code'], 'FORBIDDEN');
      expect(forbidden['d']['refId'], 'c-1');
      carolClient.send('ping', id: 'p1', d: {'ts': 1});
      expect((await carolClient.expectFrame('pong'))['d']['ts'], 1);

      // 会话不存在
      aliceClient.send('msg.send', id: 'a-1', d: {
        'clientMsgId': 'x-2',
        'convId': 'conv_missing',
        'type': 'text',
        'content': 'hi',
      });
      final notFound = await aliceClient.expectFrame('err');
      expect(notFound['d']['code'], 'NOT_FOUND');
      expect(notFound['d']['refId'], 'a-1');

      // 参数不合法
      aliceClient.send('msg.send', id: 'a-2', d: {
        'clientMsgId': 'x-3',
        'convId': convId,
        'type': 'text',
        'content': '   ',
      });
      final invalid = await aliceClient.expectFrame('err');
      expect(invalid['d']['code'], 'VALIDATION_ERROR');
      expect(invalid['d']['refId'], 'a-2');

      // 非好友
      db.execute(
        'DELETE FROM friendships WHERE (user_id = ? AND friend_id = ?) '
        'OR (user_id = ? AND friend_id = ?)',
        [alice.userId, bob.userId, bob.userId, alice.userId],
      );
      aliceClient.send('msg.send', id: 'a-3', d: {
        'clientMsgId': 'x-4',
        'convId': convId,
        'type': 'text',
        'content': '还在吗',
      });
      final notFriend = await aliceClient.expectFrame('err');
      expect(notFriend['d']['code'], 'FORBIDDEN');
      expect(notFriend['d']['message'], '对方已不是你的好友');
      expect(notFriend['d']['refId'], 'a-3');

      // 连接仍可用
      aliceClient.send('ping', id: 'p2', d: {'ts': 2});
      expect((await aliceClient.expectFrame('pong'))['d']['ts'], 2);
    });

    test('clientMsgId 冲突（不同发送者同会话）→ err VALIDATION_ERROR', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final aliceClient = await connectAuthed(alice.token);
      final bobClient = await connectAuthed(bob.token);
      addFriendship(alice.userId, bob.userId);
      final convId = app.conversationService.ensureSingleConversation(
        creatorId: alice.userId,
        peerId: bob.userId,
      );

      aliceClient.send('msg.send', id: 's1', d: {
        'clientMsgId': 'same-id',
        'convId': convId,
        'type': 'text',
        'content': 'alice',
      });
      await aliceClient.expectFrame('msg.ack');
      await bobClient.expectFrame('msg.new');

      bobClient.send('msg.send', id: 's2', d: {
        'clientMsgId': 'same-id',
        'convId': convId,
        'type': 'text',
        'content': 'bob',
      });
      final err = await bobClient.expectFrame('err');
      expect(err['d']['code'], 'VALIDATION_ERROR');
      expect(err['d']['refId'], 's2');
    });
  });
}
