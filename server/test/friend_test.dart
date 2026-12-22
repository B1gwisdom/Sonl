import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'package:sonl_server/app.dart';
import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/schema.dart';
import 'package:sonl_server/http/api_exception.dart';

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

  Future<({String token, String userId})> register(
    String username, {
    String? nickname,
  }) async {
    final (status, body) = await call(
      'POST',
      '/api/auth/register',
      body: {
        'username': username,
        'password': '123456',
        'nickname': nickname ?? '用户$username',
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

  Future<WsTestClient> connectAuthed(String token) async {
    final client = await WsTestClient.connect(port);
    clients.add(client);
    client.send('auth', id: 'auth-1', d: {'token': token});
    await client.expectFrame('auth.ok');
    return client;
  }

  Future<Map<String, dynamic>> sendRequest(
    String token,
    String toUserId, {
    String? message,
  }) async {
    final (status, body) = await call(
      'POST',
      '/api/friends/requests',
      token: token,
      body: {
        'toUserId': toUserId,
        if (message != null) 'message': message,
      },
    );
    expect(status, 200, reason: jsonEncode(body));
    return body['data'] as Map<String, dynamic>;
  }

  group('A3b 好友 REST', () {
    test('未带 Token 访问好友相关接口 → 401 AUTH_INVALID', () async {
      for (final entry in [
        ('GET', '/api/users/search?q=de'),
        ('POST', '/api/friends/requests'),
        ('GET', '/api/friends/requests'),
        ('POST', '/api/friends/requests/fr_x/accept'),
        ('POST', '/api/friends/requests/fr_x/reject'),
        ('GET', '/api/friends'),
        ('DELETE', '/api/friends/usr_x'),
      ]) {
        final (status, body) = await call(entry.$1, entry.$2);
        expect(status, 401, reason: entry.$2);
        expect(body['code'], 'AUTH_INVALID', reason: entry.$2);
      }
    });

    test('用户搜索：空 q 返回 []；子串匹配忽略大小写；排除自己；isFriend 正确', () async {
      final alice = await register('alice', nickname: '云朵一号');
      final bob = await register('bobby', nickname: 'Traveler');
      await register('carol', nickname: '云朵三号');
      addFriendship(alice.userId, bob.userId);

      final (s0, b0) = await call(
        'GET',
        '/api/users/search?q=%20%20',
        token: alice.token,
      );
      expect(s0, 200);
      expect(b0['data'], isEmpty);

      // 按用户名子串、忽略大小写，排除自己。
      final (s1, b1) = await call(
        'GET',
        '/api/users/search?q=ALI',
        token: alice.token,
      );
      expect(s1, 200);
      expect(b1['data'], isEmpty);

      // 按昵称匹配中文。
      final (s2, b2) = await call(
        'GET',
        '/api/users/search?q=${Uri.encodeQueryComponent('云朵')}',
        token: alice.token,
      );
      expect(s2, 200);
      final cloud = (b2['data'] as List).cast<Map<String, dynamic>>();
      expect(cloud.length, 1);
      expect(cloud.single['username'], 'carol');
      expect(cloud.single['isFriend'], false);

      // 按用户名大小写不敏感匹配 + isFriend。
      final (s3, b3) = await call(
        'GET',
        '/api/users/search?q=BOB',
        token: alice.token,
      );
      expect(s3, 200);
      final bobItem = (b3['data'] as List).single as Map<String, dynamic>;
      expect(bobItem['id'], bob.userId);
      expect(bobItem['online'], false);
      expect(bobItem['isFriend'], true);
      expect(
          bobItem.keys,
          containsAll([
            'id',
            'username',
            'nickname',
            'avatar',
            'bio',
            'online',
            'lastSeenAt',
            'createdAt',
          ]));

      // LIKE 通配符被转义：字面量 % 搜不到任何用户。
      final (s4, b4) = await call(
        'GET',
        '/api/users/search?q=%25',
        token: alice.token,
      );
      expect(s4, 200);
      expect(b4['data'], isEmpty);

      // 最多 20 条。
      for (var i = 0; i < 25; i++) {
        await register('bulk_${i.toString().padLeft(2, '0')}',
            nickname: '批量$i');
      }
      final (s5, b5) = await call(
        'GET',
        '/api/users/search?q=bulk',
        token: alice.token,
      );
      expect(s5, 200);
      expect((b5['data'] as List).length, 20);
    });

    test('发送申请校验：自己/不存在/非字符串/超长/已是好友/反向 pending', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');

      var (status, body) = await call(
        'POST',
        '/api/friends/requests',
        token: alice.token,
        body: {'toUserId': alice.userId},
      );
      expect(status, 400);
      expect(body['code'], 'VALIDATION_ERROR');

      (status, body) = await call(
        'POST',
        '/api/friends/requests',
        token: alice.token,
        body: {'toUserId': 123},
      );
      expect(status, 400);
      expect(body['code'], 'VALIDATION_ERROR');

      (status, body) = await call(
        'POST',
        '/api/friends/requests',
        token: alice.token,
        body: {'toUserId': 'usr_missing'},
      );
      expect(status, 404);
      expect(body['code'], 'NOT_FOUND');

      (status, body) = await call(
        'POST',
        '/api/friends/requests',
        token: alice.token,
        body: {'toUserId': bob.userId, 'message': 'x' * 101},
      );
      expect(status, 400);
      expect(body['code'], 'VALIDATION_ERROR');

      addFriendship(alice.userId, carol.userId);
      (status, body) = await call(
        'POST',
        '/api/friends/requests',
        token: alice.token,
        body: {'toUserId': carol.userId},
      );
      expect(status, 400);
      expect(body['code'], 'VALIDATION_ERROR');
      expect(body['message'], '已经是好友');

      // bob 向 alice 发申请后，alice 反向申请被拒。
      await sendRequest(bob.token, alice.userId);
      (status, body) = await call(
        'POST',
        '/api/friends/requests',
        token: alice.token,
        body: {'toUserId': bob.userId},
      );
      expect(status, 400);
      expect(body['code'], 'VALIDATION_ERROR');
      expect(body['message'], '对方已向你发送申请，请直接同意');
    });

    test('已发出 pending 申请重复提交幂等：返回同一申请，不新建', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final first =
          await sendRequest(alice.token, bob.userId, message: '我是 alice');
      expect(first['id'], startsWith('fr_'));
      expect(first['status'], 'pending');
      expect(first['message'], '我是 alice');
      expect(first['fromId'], alice.userId);
      expect(first['toId'], bob.userId);
      expect((first['fromUser'] as Map)['id'], alice.userId);
      expect((first['toUser'] as Map)['id'], bob.userId);

      final second =
          await sendRequest(alice.token, bob.userId, message: '不同文案');
      expect(second['id'], first['id']);
      expect(second['message'], '我是 alice');
      expect(
        db.select('SELECT COUNT(*) AS cnt FROM friend_requests').first['cnt'],
        1,
      );
    });

    test('申请列表：仅 pending，incoming/outgoing 正确并按创建时间倒序', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final r1 = await sendRequest(alice.token, bob.userId, message: 'r1');
      final r2 = await sendRequest(carol.token, bob.userId, message: 'r2');

      final (status, body) =
          await call('GET', '/api/friends/requests', token: bob.token);
      expect(status, 200);
      final data = body['data'] as Map<String, dynamic>;
      final incoming = (data['incoming'] as List).cast<Map<String, dynamic>>();
      expect(incoming.length, 2);
      expect(
        incoming.map((r) => r['id']).toSet(),
        {r1['id'], r2['id']},
      );
      expect(data['outgoing'], isEmpty);
      expect((incoming.first['fromUser'] as Map)['username'], isNotNull);

      final (_, aliceBody) =
          await call('GET', '/api/friends/requests', token: alice.token);
      final aliceData = aliceBody['data'] as Map<String, dynamic>;
      expect((aliceData['incoming'] as List), isEmpty);
      expect((aliceData['outgoing'] as List).length, 1);
      expect((aliceData['outgoing'] as List).first['id'], r1['id']);

      // 拒绝后不再出现在 pending 列表。
      await call(
        'POST',
        '/api/friends/requests/${r1['id']}/reject',
        token: bob.token,
      );
      final (_, afterBody) =
          await call('GET', '/api/friends/requests', token: bob.token);
      final after = afterBody['data'] as Map<String, dynamic>;
      expect((after['incoming'] as List).length, 1);
      expect((after['incoming'] as List).first['id'], r2['id']);
    });

    test('同意：仅被申请人可操作；事务写双向好友并生成单聊；好友列表互见', () async {
      final alice = await register('alice', nickname: 'A');
      final bob = await register('bob', nickname: 'B');
      final carol = await register('carol', nickname: 'C');
      final request = await sendRequest(alice.token, bob.userId);

      // 非被申请人（包括申请人自己）不能处理。
      for (final token in [carol.token, alice.token]) {
        final (s, b) = await call(
          'POST',
          '/api/friends/requests/${request['id']}/accept',
          token: token,
        );
        expect(s, 403);
        expect(b['code'], 'FORBIDDEN');
        final (sr, br) = await call(
          'POST',
          '/api/friends/requests/${request['id']}/reject',
          token: token,
        );
        expect(sr, 403);
        expect(br['code'], 'FORBIDDEN');
      }
      var (s, b) = await call(
        'POST',
        '/api/friends/requests/fr_missing/accept',
        token: bob.token,
      );
      expect(s, 404);
      expect(b['code'], 'NOT_FOUND');

      (s, b) = await call(
        'POST',
        '/api/friends/requests/${request['id']}/accept',
        token: bob.token,
      );
      expect(s, 200, reason: jsonEncode(b));
      final data = b['data'] as Map<String, dynamic>;
      expect((data['friend'] as Map)['id'], alice.userId);
      final conv = data['conversation'] as Map<String, dynamic>;
      expect(conv['id'], startsWith('conv_'));
      expect(conv['type'], 'single');
      expect((conv['peer'] as Map)['id'], alice.userId);
      expect(
        (conv['memberIds'] as List).toSet(),
        {alice.userId, bob.userId},
      );

      expect(
          app.conversationService.areFriends(alice.userId, bob.userId), true);
      expect(
          app.conversationService.areFriends(bob.userId, alice.userId), true);

      // 重复同意返回 400。
      (s, b) = await call(
        'POST',
        '/api/friends/requests/${request['id']}/accept',
        token: bob.token,
      );
      expect(s, 400);
      expect(b['code'], 'VALIDATION_ERROR');

      // 好友列表互见。
      final (_, aliceFriends) =
          await call('GET', '/api/friends', token: alice.token);
      expect(
        (aliceFriends['data'] as List).map((u) => u['id']),
        contains(bob.userId),
      );
      final (_, bobFriends) =
          await call('GET', '/api/friends', token: bob.token);
      expect(
        (bobFriends['data'] as List).map((u) => u['id']),
        contains(alice.userId),
      );
      final (_, pendingBody) =
          await call('GET', '/api/friends/requests', token: bob.token);
      final pending = pendingBody['data'] as Map<String, dynamic>;
      expect(pending['incoming'], isEmpty);
      expect(pending['outgoing'], isEmpty);

      // 已有单聊时通过 POST /api/conversations 复用同一会话。
      final (sc, cb) = await call(
        'POST',
        '/api/conversations',
        token: alice.token,
        body: {
          'type': 'single',
          'memberIds': [bob.userId],
        },
      );
      expect(sc, 200, reason: jsonEncode(cb));
      expect((cb['data'] as Map)['id'], conv['id']);
    });

    test('同意复用已有单聊会话（删好友后重新申请同意）', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      addFriendship(alice.userId, bob.userId);
      final existingConv = app.conversationService.ensureSingleConversation(
        creatorId: alice.userId,
        peerId: bob.userId,
      );
      final (sd, _) = await call('DELETE', '/api/friends/${bob.userId}',
          token: alice.token);
      expect(sd, 200);

      final request = await sendRequest(alice.token, bob.userId);
      final (s, b) = await call(
        'POST',
        '/api/friends/requests/${request['id']}/accept',
        token: bob.token,
      );
      expect(s, 200, reason: jsonEncode(b));
      final conv = (b['data'] as Map)['conversation'] as Map<String, dynamic>;
      expect(conv['id'], existingConv);
    });

    test('拒绝：返回 ok，状态 rejected；被拒后可重新申请', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final request = await sendRequest(alice.token, bob.userId);
      final (s, b) = await call(
        'POST',
        '/api/friends/requests/${request['id']}/reject',
        token: bob.token,
      );
      expect(s, 200);
      expect(b['data'], {'ok': true});
      expect(
        db.select('SELECT status FROM friend_requests WHERE id = ?',
            [request['id']]).first['status'],
        'rejected',
      );
      expect(
          app.conversationService.areFriends(alice.userId, bob.userId), false);

      // 旧申请不能再同意/拒绝。
      final (sa, ba) = await call(
        'POST',
        '/api/friends/requests/${request['id']}/accept',
        token: bob.token,
      );
      expect(sa, 400);
      expect(ba['code'], 'VALIDATION_ERROR');

      final again = await sendRequest(alice.token, bob.userId);
      expect(again['id'], isNot(request['id']));
    });

    test('好友列表排序：在线优先，再按昵称升序', () async {
      final alice = await register('alice');
      final bob = await register('bob', nickname: 'Zebra');
      final carol = await register('carol', nickname: 'Apple');
      addFriendship(alice.userId, bob.userId);
      addFriendship(alice.userId, carol.userId);

      // 都离线：按昵称 Apple(carol) 在 Zebra(bob) 前。
      var (s, b) = await call('GET', '/api/friends', token: alice.token);
      expect(s, 200);
      expect(
        (b['data'] as List).map((u) => u['username']),
        ['carol', 'bob'],
      );

      // bob 上线：在线优先，即使昵称靠后。
      await connectAuthed(bob.token);
      (s, b) = await call('GET', '/api/friends', token: alice.token);
      final list = (b['data'] as List).cast<Map<String, dynamic>>();
      expect(list.map((u) => u['username']), ['bob', 'carol']);
      expect(list.first['online'], true);
      expect(list.last['online'], false);
    });

    test('删除好友：非好友 404；删除双向关系但保留会话；单聊发消息被拒 403', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      addFriendship(alice.userId, bob.userId);
      final convId = app.conversationService.ensureSingleConversation(
        creatorId: alice.userId,
        peerId: bob.userId,
      );

      var (s, b) = await call('DELETE', '/api/friends/${alice.userId}',
          token: alice.token);
      expect(s, 404);
      expect(b['code'], 'NOT_FOUND');

      (s, b) = await call('DELETE', '/api/friends/${bob.userId}',
          token: alice.token);
      expect(s, 200);
      expect(b['data'], {'ok': true});
      expect(
          app.conversationService.areFriends(alice.userId, bob.userId), false);
      expect(
          app.conversationService.areFriends(bob.userId, alice.userId), false);

      // 会话保留。
      final (_, convBody) =
          await call('GET', '/api/conversations', token: bob.token);
      expect(
        (convBody['data'] as List).map((c) => c['id']),
        contains(convId),
      );

      // 单聊发消息被拒。
      Object? error;
      try {
        app.messageService.sendMessage(
          senderId: alice.userId,
          clientMsgId: 'after-delete',
          convId: convId,
          type: 'text',
          content: '还在吗',
        );
      } catch (e) {
        error = e;
      }
      expect(error, isA<ApiException>());
      expect((error as ApiException).code, 'FORBIDDEN');
      expect(error.message, '对方已不是你的好友');
    });
  });

  group('A3b 好友 WS 推送', () {
    test('新申请推送给在线被申请人（pending），离线申请人不影响 REST', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final bobClient = await connectAuthed(bob.token);

      final request = await sendRequest(alice.token, bob.userId, message: 'hi');
      final push = await bobClient.expectFrame('friend.request');
      final pushed = push['d']['request'] as Map<String, dynamic>;
      expect(pushed['id'], request['id']);
      expect(pushed['status'], 'pending');
      expect(pushed['message'], 'hi');
      expect((pushed['fromUser'] as Map)['id'], alice.userId);
      expect((pushed['toUser'] as Map)['id'], bob.userId);
      expect(push['d'].containsKey('conversation'), false);

      // 幂等重发不再推送（下一帧应为 pong，而不是第二条 friend.request）。
      await sendRequest(alice.token, bob.userId);
      bobClient.send('ping', id: 'p1', d: {'ts': 7});
      final pong = await bobClient.expectFrame('pong');
      expect(pong['d']['ts'], 7);
    });

    test('同意后向申请人推送 friend.request(accepted) + conversation', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final aliceClient = await connectAuthed(alice.token);
      final bobClient = await connectAuthed(bob.token);

      final request = await sendRequest(alice.token, bob.userId);
      // bob 先收到新申请推送。
      final pendingPush = await bobClient.expectFrame('friend.request');
      expect(pendingPush['d']['request']['status'], 'pending');
      final (s, b) = await call(
        'POST',
        '/api/friends/requests/${request['id']}/accept',
        token: bob.token,
      );
      expect(s, 200, reason: jsonEncode(b));

      final push = await aliceClient.expectFrame('friend.request');
      final d = push['d'] as Map<String, dynamic>;
      final pushed = d['request'] as Map<String, dynamic>;
      expect(pushed['id'], request['id']);
      expect(pushed['status'], 'accepted');
      final conv = d['conversation'] as Map<String, dynamic>;
      expect(conv['type'], 'single');
      expect((conv['peer'] as Map)['id'], bob.userId);
      expect((conv['memberIds'] as List).toSet(), {alice.userId, bob.userId});

      // 被申请人（操作者）不收 friend.request 推送。
      bobClient.send('ping', id: 'p2', d: {'ts': 8});
      final pong = await bobClient.expectFrame('pong');
      expect(pong['d']['ts'], 8);
    });

    test('拒绝后向申请人推送 friend.request(rejected)', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final aliceClient = await connectAuthed(alice.token);
      await connectAuthed(bob.token);

      final request = await sendRequest(alice.token, bob.userId);
      final (s, _) = await call(
        'POST',
        '/api/friends/requests/${request['id']}/reject',
        token: bob.token,
      );
      expect(s, 200);
      final push = await aliceClient.expectFrame('friend.request');
      final pushed = push['d']['request'] as Map<String, dynamic>;
      expect(pushed['id'], request['id']);
      expect(pushed['status'], 'rejected');
      expect((push['d'] as Map).containsKey('conversation'), false);
    });
  });
}
