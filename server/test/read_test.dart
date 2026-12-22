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
        'INSERT OR IGNORE INTO friendships (user_id, friend_id, created_at) '
        'VALUES (?, ?, ?)',
        [pair[0], pair[1], now],
      );
    }
  }

  String ensureSingle(String a, String b) {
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

  Future<Map<String, dynamic>> getConversation(
    String token,
    String convId,
  ) async {
    final (status, body) =
        await call('GET', '/api/conversations', token: token);
    expect(status, 200, reason: jsonEncode(body));
    return (body['data'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((c) => c['id'] == convId);
  }

  int lastReadSeq(String convId, String userId) {
    return db.select(
      'SELECT last_read_seq FROM conversation_members '
      'WHERE conv_id = ? AND user_id = ?',
      [convId, userId],
    ).first['last_read_seq'] as int;
  }

  Future<WsTestClient> connectAuthed(String token) async {
    final client = await WsTestClient.connect(port);
    clients.add(client);
    client.send('auth', id: 'auth-1', d: {'token': token});
    await client.expectFrame('auth.ok');
    return client;
  }

  group('A5 已读回执 REST', () {
    test('未带 Token → 401；非法参数/不存在/非成员返回对应错误', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final convId = ensureSingle(alice.userId, bob.userId);
      sendText(alice.userId, convId, 'm1', 'hi');

      var (s, b) = await call(
        'POST',
        '/api/conversations/$convId/read',
        body: {'seq': 1},
      );
      expect(s, 401);
      expect(b['code'], 'AUTH_INVALID');

      (s, b) = await call(
        'POST',
        '/api/conversations/conv_missing/read',
        token: alice.token,
        body: {'seq': 1},
      );
      expect(s, 404);
      expect(b['code'], 'NOT_FOUND');

      (s, b) = await call(
        'POST',
        '/api/conversations/$convId/read',
        token: carol.token,
        body: {'seq': 1},
      );
      expect(s, 403);
      expect(b['code'], 'FORBIDDEN');

      for (final body in [
        <String, dynamic>{},
        {'seq': -1},
        {'seq': 1.5},
        {'seq': '1'},
        {'seq': true},
      ]) {
        (s, b) = await call(
          'POST',
          '/api/conversations/$convId/read',
          token: alice.token,
          body: body,
        );
        expect(s, 400, reason: '$body -> ${jsonEncode(b)}');
        expect(b['code'], 'VALIDATION_ERROR', reason: '$body');
      }
    });

    test('更新 last_read_seq 并影响 unread；超过 lastSeq 截断到 lastSeq', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final convId = ensureSingle(alice.userId, bob.userId);
      for (var i = 1; i <= 5; i++) {
        sendText(
          i.isOdd ? alice.userId : bob.userId,
          convId,
          'm$i',
          '消息$i',
        );
      }

      // bob 有 alice 的 1/3/5 三条未读。
      var bobConv = await getConversation(bob.token, convId);
      expect(bobConv['unread'], 3);

      // bob 读到 3：剩余未读为 alice 的第 5 条。
      var (s, b) = await call(
        'POST',
        '/api/conversations/$convId/read',
        token: bob.token,
        body: {'seq': 3},
      );
      expect(s, 200);
      expect(b['data'], {'ok': true});
      expect(lastReadSeq(convId, bob.userId), 3);
      bobConv = await getConversation(bob.token, convId);
      expect(bobConv['unread'], 1);

      // 超过 lastSeq 截断到 5。
      (s, b) = await call(
        'POST',
        '/api/conversations/$convId/read',
        token: bob.token,
        body: {'seq': 100},
      );
      expect(s, 200);
      expect(lastReadSeq(convId, bob.userId), 5);
      bobConv = await getConversation(bob.token, convId);
      expect(bobConv['unread'], 0);

      // alice 读到 2：alice 视角未读为 bob 的 seq 2/4 中 >2 的 seq 4。
      (s, _) = await call(
        'POST',
        '/api/conversations/$convId/read',
        token: alice.token,
        body: {'seq': 2},
      );
      expect(s, 200);
      final aliceConv = await getConversation(alice.token, convId);
      expect(aliceConv['unread'], 1);
      expect(lastReadSeq(convId, alice.userId), 2);
    });

    test('已读序号单调不回退；新消息继续累加未读', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final convId = ensureSingle(alice.userId, bob.userId);
      for (var i = 1; i <= 5; i++) {
        sendText(i.isOdd ? alice.userId : bob.userId, convId, 'm$i', 'm$i');
      }

      await call(
        'POST',
        '/api/conversations/$convId/read',
        token: bob.token,
        body: {'seq': 3},
      );
      // 回退上报 1：保持 3。
      final (s, _) = await call(
        'POST',
        '/api/conversations/$convId/read',
        token: bob.token,
        body: {'seq': 1},
      );
      expect(s, 200);
      expect(lastReadSeq(convId, bob.userId), 3);
      var bobConv = await getConversation(bob.token, convId);
      expect(bobConv['unread'], 1);

      // 新消息 seq 6（alice 发）→ bob 未读 +1。
      sendText(alice.userId, convId, 'm6', '新消息');
      bobConv = await getConversation(bob.token, convId);
      expect(bobConv['lastSeq'], 6);
      expect(bobConv['unread'], 2);

      // 上报 4：前进到 4，剩余未读为 alice 的 seq 5、6 共 2 条。
      await call(
        'POST',
        '/api/conversations/$convId/read',
        token: bob.token,
        body: {'seq': 4},
      );
      expect(lastReadSeq(convId, bob.userId), 4);
      bobConv = await getConversation(bob.token, convId);
      expect(bobConv['unread'], 2);
    });

    test('REST 已读后向其他在线成员广播 msg.read，且不推给操作者本人', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final aliceClient = await connectAuthed(alice.token);
      final bobClient = await connectAuthed(bob.token);
      final convId = ensureSingle(alice.userId, bob.userId);
      sendText(alice.userId, convId, 'm1', 'hi');

      final (s, _) = await call(
        'POST',
        '/api/conversations/$convId/read',
        token: bob.token,
        body: {'seq': 1},
      );
      expect(s, 200);
      final frame = await aliceClient.expectFrame('msg.read');
      expect(frame['d'], {
        'convId': convId,
        'userId': bob.userId,
        'seq': 1,
      });

      // bob 自己不会收到 msg.read。
      bobClient.send('ping', id: 'b1', d: {'ts': 11});
      expect((await bobClient.expectFrame('pong'))['d']['ts'], 11);
    });
  });

  group('A5 msg.read WS 帧与离线补拉', () {
    test('C→S msg.read：更新已读并向其他在线成员广播；参数截断到 lastSeq', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final aliceClient = await connectAuthed(alice.token);
      final bobClient = await connectAuthed(bob.token);
      final convId = ensureSingle(alice.userId, bob.userId);
      for (var i = 1; i <= 3; i++) {
        sendText(alice.userId, convId, 'm$i', 'm$i');
      }

      bobClient.send('msg.read', id: 'r1', d: {'convId': convId, 'seq': 2});
      final frame = await aliceClient.expectFrame('msg.read');
      expect(frame['d'], {
        'convId': convId,
        'userId': bob.userId,
        'seq': 2,
      });
      expect(lastReadSeq(convId, bob.userId), 2);
      var bobConv = await getConversation(bob.token, convId);
      expect(bobConv['unread'], 1);

      // 上报 99 截断为 lastSeq=3。
      bobClient.send('msg.read', id: 'r2', d: {'convId': convId, 'seq': 99});
      final frame2 = await aliceClient.expectFrame('msg.read');
      expect(frame2['d']['seq'], 3);
      expect(lastReadSeq(convId, bob.userId), 3);
      bobConv = await getConversation(bob.token, convId);
      expect(bobConv['unread'], 0);

      // 操作者本人不收自己的 msg.read。
      bobClient.send('ping', id: 'b1', d: {'ts': 21});
      expect((await bobClient.expectFrame('pong'))['d']['ts'], 21);
    });

    test('msg.read 错误路径：非成员 FORBIDDEN、非法 seq、会话不存在，连接保持可用', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final carolClient = await connectAuthed(carol.token);
      final convId = ensureSingle(alice.userId, bob.userId);
      sendText(alice.userId, convId, 'm1', 'hi');

      carolClient.send('msg.read', id: 'c1', d: {'convId': convId, 'seq': 1});
      var err = await carolClient.expectFrame('err');
      expect(err['d']['code'], 'FORBIDDEN');
      expect(err['d']['refId'], 'c1');

      carolClient.send('msg.read', id: 'c2', d: {'convId': convId, 'seq': -1});
      err = await carolClient.expectFrame('err');
      expect(err['d']['code'], 'FORBIDDEN');

      final aliceClient = await connectAuthed(alice.token);
      aliceClient.send('msg.read', id: 'a1', d: {'convId': convId, 'seq': 'x'});
      err = await aliceClient.expectFrame('err');
      expect(err['d']['code'], 'VALIDATION_ERROR');
      expect(err['d']['refId'], 'a1');

      aliceClient.send('msg.read', id: 'a2', d: {'convId': convId});
      err = await aliceClient.expectFrame('err');
      expect(err['d']['code'], 'VALIDATION_ERROR');
      expect(err['d']['refId'], 'a2');

      aliceClient
          .send('msg.read', id: 'a3', d: {'convId': 'conv_missing', 'seq': 1});
      err = await aliceClient.expectFrame('err');
      expect(err['d']['code'], 'NOT_FOUND');
      expect(err['d']['refId'], 'a3');

      // 连接仍可用。
      aliceClient.send('ping', id: 'a4', d: {'ts': 31});
      expect((await aliceClient.expectFrame('pong'))['d']['ts'], 31);
    });

    test('离线期间消息重连后 afterSeq 补齐且不重复；已读后未读清零', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final aliceClient = await connectAuthed(alice.token);
      final convId = ensureSingle(alice.userId, bob.userId);

      // bob 离线期间 alice 发 3 条。
      for (var i = 1; i <= 3; i++) {
        aliceClient.send('msg.send', id: 's$i', d: {
          'clientMsgId': 'off-$i',
          'convId': convId,
          'type': 'text',
          'content': '离线消息 $i',
        });
        await aliceClient.expectFrame('msg.ack');
      }

      // bob 重新上线：先 afterSeq=0 补拉。
      var (s, b) = await call(
        'GET',
        '/api/conversations/$convId/messages?afterSeq=0&limit=100',
        token: bob.token,
      );
      expect(s, 200);
      final batch1 = (b['data'] as List).cast<Map<String, dynamic>>();
      expect(batch1.map((m) => m['seq']), [1, 2, 3]);
      expect(batch1.length, 3);
      final bobConvBefore = await getConversation(bob.token, convId);
      expect(bobConvBefore['unread'], 3);

      // 上报已读 3。
      final bobClient = await connectAuthed(bob.token);
      bobClient.send('msg.read', id: 'r1', d: {'convId': convId, 'seq': 3});
      // alice 先收到 bob 上线 presence（两人是好友），再收到 msg.read。
      Map<String, dynamic>? readFrame;
      for (var i = 0; i < 2; i++) {
        final frame = await aliceClient.nextFrame();
        if (frame['t'] == 'msg.read') readFrame = frame;
      }
      expect(readFrame, isNotNull);
      expect(readFrame!['d']['seq'], 3);
      final bobConvAfter = await getConversation(bob.token, convId);
      expect(bobConvAfter['unread'], 0);

      // 又发 2 条；bob 用 afterSeq=3 增量补齐不重复。
      for (var i = 4; i <= 5; i++) {
        aliceClient.send('msg.send', id: 's$i', d: {
          'clientMsgId': 'off-$i',
          'convId': convId,
          'type': 'text',
          'content': '离线消息 $i',
        });
        await aliceClient.expectFrame('msg.ack');
        final pushed = await bobClient.expectFrame('msg.new');
        expect(pushed['d']['message']['seq'], i);
      }
      (s, b) = await call(
        'GET',
        '/api/conversations/$convId/messages?afterSeq=3&limit=100',
        token: bob.token,
      );
      expect(s, 200);
      final batch2 = (b['data'] as List).cast<Map<String, dynamic>>();
      expect(batch2.map((m) => m['seq']), [4, 5]);

      // 再次 afterSeq=5 返回空，且总数仍为 5（幂等去重后不重复）。
      (s, b) = await call(
        'GET',
        '/api/conversations/$convId/messages?afterSeq=5',
        token: bob.token,
      );
      expect(s, 200);
      expect(b['data'], isEmpty);
      expect(
        db.select(
          'SELECT COUNT(*) AS cnt FROM messages WHERE conv_id = ?',
          [convId],
        ).first['cnt'],
        5,
      );
    });
  });
}
