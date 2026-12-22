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

  Future<WsTestClient> connectAuthed(String token) async {
    final client = await WsTestClient.connect(port);
    clients.add(client);
    client.send('auth', id: 'auth-1', d: {'token': token});
    await client.expectFrame('auth.ok');
    return client;
  }

  Future<Map<String, dynamic>> createGroup(
    String token,
    String name,
    List<String> memberIds,
  ) async {
    final (status, body) = await call(
      'POST',
      '/api/conversations',
      token: token,
      body: {
        'type': 'group',
        'name': name,
        'memberIds': memberIds,
      },
    );
    expect(status, 200, reason: jsonEncode(body));
    return body['data'] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createSingle(
    String token,
    String peerId,
  ) async {
    final (status, body) = await call(
      'POST',
      '/api/conversations',
      token: token,
      body: {
        'type': 'single',
        'memberIds': [peerId],
      },
    );
    expect(status, 200, reason: jsonEncode(body));
    return body['data'] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> postMessage(
    WsTestClient client,
    String convId,
    String clientMsgId,
    String content,
  ) async {
    client.send('msg.send', id: 'send-$clientMsgId', d: {
      'clientMsgId': clientMsgId,
      'convId': convId,
      'type': 'text',
      'content': content,
    });
    return await client.expectFrame('msg.ack');
  }

  group('A4 会话创建与群聊 REST', () {
    test('未带 Token 访问 → 401 AUTH_INVALID', () async {
      for (final entry in [
        ('POST', '/api/conversations'),
        ('GET', '/api/groups'),
        ('POST', '/api/conversations/conv_x/members'),
        ('DELETE', '/api/conversations/conv_x/members/usr_x'),
      ]) {
        final (status, body) = await call(entry.$1, entry.$2);
        expect(status, 401, reason: entry.$2);
        expect(body['code'], 'AUTH_INVALID', reason: entry.$2);
      }
    });

    test('POST /api/conversations：type 省略按 single；校验与复用', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      addFriendship(alice.userId, bob.userId);

      // 省略 type，memberIds 恰好 [peerId]。
      final (s1, b1) = await call(
        'POST',
        '/api/conversations',
        token: alice.token,
        body: {
          'memberIds': [bob.userId],
        },
      );
      expect(s1, 200, reason: jsonEncode(b1));
      final created = b1['data'] as Map<String, dynamic>;
      expect(created['type'], 'single');
      expect(created['peer']['id'], bob.userId);
      expect(created['memberIds'].toSet(), {alice.userId, bob.userId});
      expect(created['lastMessage'], isNull);
      expect(created['lastSeq'], 0);
      expect(created['unread'], 0);

      // 重复调用复用同一会话。
      final again = await createSingle(alice.token, bob.userId);
      expect(again['id'], created['id']);

      // 非法参数。
      final invalidCases = <Map<String, dynamic>>[
        {
          'type': 'weird',
          'memberIds': [bob.userId]
        },
        {'type': 'single', 'memberIds': []},
        {
          'type': 'single',
          'memberIds': [bob.userId, alice.userId]
        },
        {'type': 'single'},
        {
          'type': 'single',
          'memberIds': [alice.userId]
        },
        {'type': 'single', 'memberIds': 'bob'},
      ];
      for (final body in invalidCases) {
        final (s, b) = await call(
          'POST',
          '/api/conversations',
          token: alice.token,
          body: body,
        );
        expect(s, 400, reason: '$body -> ${jsonEncode(b)}');
        expect(b['code'], 'VALIDATION_ERROR', reason: '$body');
      }

      // 非好友 403；不存在 404。
      var (s, b) = await call(
        'POST',
        '/api/conversations',
        token: alice.token,
        body: {
          'type': 'single',
          'memberIds': [carol.userId],
        },
      );
      expect(s, 403);
      expect(b['code'], 'FORBIDDEN');

      (s, b) = await call(
        'POST',
        '/api/conversations',
        token: alice.token,
        body: {
          'type': 'single',
          'memberIds': ['usr_missing'],
        },
      );
      expect(s, 404);
      expect(b['code'], 'NOT_FOUND');
    });

    test('建群校验：群名/成员数/不存在/非好友', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final stranger = await register('stranger');
      addFriendship(alice.userId, bob.userId);

      for (final body in [
        {
          'type': 'group',
          'name': '',
          'memberIds': [bob.userId]
        },
        {
          'type': 'group',
          'name': '   ',
          'memberIds': [bob.userId]
        },
        {
          'type': 'group',
          'name': 'x' * 31,
          'memberIds': [bob.userId]
        },
        {
          'type': 'group',
          'name': 123,
          'memberIds': [bob.userId]
        },
        {'type': 'group', 'name': '群', 'memberIds': []},
        {
          'type': 'group',
          'name': '群',
          'memberIds': [alice.userId]
        },
        {'type': 'group', 'name': '群'},
      ]) {
        final (s, b) = await call(
          'POST',
          '/api/conversations',
          token: alice.token,
          body: body,
        );
        expect(s, 400, reason: '$body -> ${jsonEncode(b)}');
        expect(b['code'], 'VALIDATION_ERROR', reason: '$body');
      }

      var (s, b) = await call(
        'POST',
        '/api/conversations',
        token: alice.token,
        body: {
          'type': 'group',
          'name': '群',
          'memberIds': ['usr_missing'],
        },
      );
      expect(s, 404);
      expect(b['code'], 'NOT_FOUND');

      (s, b) = await call(
        'POST',
        '/api/conversations',
        token: alice.token,
        body: {
          'type': 'group',
          'name': '群',
          'memberIds': [bob.userId, stranger.userId],
        },
      );
      expect(s, 403);
      expect(b['code'], 'FORBIDDEN');
    });

    test('建群成功：创建者自动 owner、成员去重/忽略自己、GET /api/groups 仅群聊', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      addFriendship(alice.userId, bob.userId);
      addFriendship(alice.userId, carol.userId);
      addFriendship(bob.userId, carol.userId);
      // 单聊会话不应出现在 /api/groups。
      await createSingle(alice.token, bob.userId);

      final (status, body) = await call(
        'POST',
        '/api/conversations',
        token: alice.token,
        body: {
          'type': 'group',
          'name': '  周末小分队  ',
          'memberIds': [bob.userId, carol.userId, bob.userId, alice.userId],
        },
      );
      expect(status, 200, reason: jsonEncode(body));
      final group = body['data'] as Map<String, dynamic>;
      expect(group['id'], startsWith('conv_'));
      expect(group['type'], 'group');
      expect(group['name'], '周末小分队');
      expect(group['ownerId'], alice.userId);
      expect(group['peer'], isNull);
      expect(
        (group['memberIds'] as List).toSet(),
        {alice.userId, bob.userId, carol.userId},
      );
      expect((group['memberIds'] as List).length, 3);
      expect((group['members'] as List).length, 3);
      expect(group['lastMessage'], isNull);
      expect(group['lastSeq'], 0);
      expect(group['unread'], 0);
      expect(group['lastMsgAt'], group['createdAt']);
      expect(
        db.select(
          'SELECT role FROM conversation_members '
          'WHERE conv_id = ? AND user_id = ?',
          [group['id'], alice.userId],
        ).first['role'],
        'owner',
      );

      final (sg, bg) = await call('GET', '/api/groups', token: bob.token);
      expect(sg, 200);
      final groups = (bg['data'] as List).cast<Map<String, dynamic>>();
      expect(groups.length, 1);
      expect(groups.single['id'], group['id']);

      final (_, allBody) =
          await call('GET', '/api/conversations', token: alice.token);
      final all = (allBody['data'] as List).cast<Map<String, dynamic>>();
      expect(all.length, 2);
      expect(all.where((c) => c['type'] == 'group').length, 1);
    });

    test('POST members：邀请成员、校验、last_read_seq 初始化为当前 lastSeq、忽略已有成员', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final dave = await register('dave');
      addFriendship(alice.userId, bob.userId);
      addFriendship(alice.userId, carol.userId);
      final single = await createSingle(alice.token, bob.userId);
      final group = await createGroup(alice.token, '测试群', [bob.userId]);
      final groupId = group['id'] as String;

      // 造 2 条消息，验证新成员 last_read_seq 初始化。
      final aliceClient = await connectAuthed(alice.token);
      await postMessage(aliceClient, groupId, 'g-1', '第一条');
      await postMessage(aliceClient, groupId, 'g-2', '第二条');

      // 单聊不允许成员管理。
      var (s, b) = await call(
        'POST',
        '/api/conversations/${single['id']}/members',
        token: alice.token,
        body: {
          'userIds': [carol.userId],
        },
      );
      expect(s, 403);
      expect(b['code'], 'FORBIDDEN');

      // 会话不存在 404。
      (s, b) = await call(
        'POST',
        '/api/conversations/conv_missing/members',
        token: alice.token,
        body: {
          'userIds': [carol.userId],
        },
      );
      expect(s, 404);
      expect(b['code'], 'NOT_FOUND');

      // 非成员 403。
      (s, b) = await call(
        'POST',
        '/api/conversations/$groupId/members',
        token: carol.token,
        body: {
          'userIds': [dave.userId],
        },
      );
      expect(s, 403);
      expect(b['code'], 'FORBIDDEN');

      // 参数非法 / 用户不存在。
      for (final userIds in [
        <String>[],
        'bad',
      ]) {
        (s, b) = await call(
          'POST',
          '/api/conversations/$groupId/members',
          token: alice.token,
          body: {'userIds': userIds},
        );
        expect(s, 400);
        expect(b['code'], 'VALIDATION_ERROR');
      }
      (s, b) = await call(
        'POST',
        '/api/conversations/$groupId/members',
        token: alice.token,
        body: {
          'userIds': ['usr_missing'],
        },
      );
      expect(s, 404);
      expect(b['code'], 'NOT_FOUND');

      // bob（普通成员）邀请 carol，重复传入已有成员 bob 与自己。
      (s, b) = await call(
        'POST',
        '/api/conversations/$groupId/members',
        token: bob.token,
        body: {
          'userIds': [carol.userId, bob.userId, carol.userId, alice.userId],
        },
      );
      expect(s, 200, reason: jsonEncode(b));
      final updated = b['data'] as Map<String, dynamic>;
      expect(
        (updated['memberIds'] as List).toSet(),
        {alice.userId, bob.userId, carol.userId},
      );
      expect((updated['memberIds'] as List).length, 3);
      expect(updated['lastSeq'], 2);

      // carol 的 last_read_seq = 2 → unread 为 0。
      final (_, carolConvs) =
          await call('GET', '/api/conversations', token: carol.token);
      final carolGroup = (carolConvs['data'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((c) => c['id'] == groupId);
      expect(carolGroup['lastSeq'], 2);
      expect(carolGroup['unread'], 0);
      expect(
        db.select(
          'SELECT last_read_seq FROM conversation_members '
          'WHERE conv_id = ? AND user_id = ?',
          [groupId, carol.userId],
        ).first['last_read_seq'],
        2,
      );

      // 再次邀请同样成员：不改动成员数。
      (s, b) = await call(
        'POST',
        '/api/conversations/$groupId/members',
        token: alice.token,
        body: {
          'userIds': [carol.userId],
        },
      );
      expect(s, 200);
      final count = db.select(
        'SELECT COUNT(*) AS cnt FROM conversation_members WHERE conv_id = ?',
        [groupId],
      ).first['cnt'];
      expect(count, 3);
    });

    test('DELETE members：权限、退群、群主移除、群主转移、最后成员', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final dave = await register('dave');
      addFriendship(alice.userId, bob.userId);
      addFriendship(alice.userId, carol.userId);
      final single = await createSingle(alice.token, bob.userId);
      final group =
          await createGroup(alice.token, '测试群', [bob.userId, carol.userId]);
      final groupId = group['id'] as String;

      // 单聊 403。
      var (s, b) = await call(
        'DELETE',
        '/api/conversations/${single['id']}/members/${bob.userId}',
        token: alice.token,
      );
      expect(s, 403);
      expect(b['code'], 'FORBIDDEN');

      // 非成员 403。
      (s, b) = await call(
        'DELETE',
        '/api/conversations/$groupId/members/${bob.userId}',
        token: dave.token,
      );
      expect(s, 403);
      expect(b['code'], 'FORBIDDEN');

      // 普通成员不能移除他人。
      (s, b) = await call(
        'DELETE',
        '/api/conversations/$groupId/members/${carol.userId}',
        token: bob.token,
      );
      expect(s, 403);
      expect(b['code'], 'FORBIDDEN');

      // 群主移除不存在的成员 404。
      (s, b) = await call(
        'DELETE',
        '/api/conversations/$groupId/members/${dave.userId}',
        token: alice.token,
      );
      expect(s, 404);
      expect(b['code'], 'NOT_FOUND');

      // bob 自己退群：会话列表不再可见，拉历史 403。
      (s, b) = await call(
        'DELETE',
        '/api/conversations/$groupId/members/${bob.userId}',
        token: bob.token,
      );
      expect(s, 200);
      expect(b['data'], {'ok': true});
      final (_, bobConvs) =
          await call('GET', '/api/conversations', token: bob.token);
      expect(
        (bobConvs['data'] as List).map((c) => c['id']),
        isNot(contains(groupId)),
      );
      (s, b) = await call(
        'GET',
        '/api/conversations/$groupId/messages',
        token: bob.token,
      );
      expect(s, 403);
      expect(b['code'], 'FORBIDDEN');

      // alice（群主）退群且仍有 carol：群主转移给最早加入的 carol。
      (s, b) = await call(
        'DELETE',
        '/api/conversations/$groupId/members/${alice.userId}',
        token: alice.token,
      );
      expect(s, 200);
      final (_, carolConvs) =
          await call('GET', '/api/conversations', token: carol.token);
      final carolGroup = (carolConvs['data'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((c) => c['id'] == groupId);
      expect(carolGroup['ownerId'], carol.userId);
      expect(
        db.select(
          'SELECT role FROM conversation_members '
          'WHERE conv_id = ? AND user_id = ?',
          [groupId, carol.userId],
        ).first['role'],
        'owner',
      );
      final (_, aliceConvs) =
          await call('GET', '/api/conversations', token: alice.token);
      expect(
        (aliceConvs['data'] as List).map((c) => c['id']),
        isNot(contains(groupId)),
      );

      // 最后一位成员退群不报错。
      (s, b) = await call(
        'DELETE',
        '/api/conversations/$groupId/members/${carol.userId}',
        token: carol.token,
      );
      expect(s, 200);
      expect(
        db.select(
          'SELECT owner_id FROM conversations WHERE id = ?',
          [groupId],
        ).first['owner_id'],
        isNull,
      );
    });

    test('群主移除成员不改变群主；群主转移后新群主可继续管理成员', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final dave = await register('dave');
      addFriendship(alice.userId, bob.userId);
      addFriendship(alice.userId, carol.userId);
      addFriendship(alice.userId, dave.userId);
      final group =
          await createGroup(alice.token, '测试群', [bob.userId, carol.userId]);
      final groupId = group['id'] as String;

      // 群主移除普通成员后，群主仍是 alice。
      var (s, b) = await call(
        'DELETE',
        '/api/conversations/$groupId/members/${bob.userId}',
        token: alice.token,
      );
      expect(s, 200);
      expect(b['data'], {'ok': true});
      final (_, aliceConvs) =
          await call('GET', '/api/conversations', token: alice.token);
      final aliceGroup = (aliceConvs['data'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((c) => c['id'] == groupId);
      expect(aliceGroup['ownerId'], alice.userId);

      // 拉入 dave 后群主 alice 退群，群主转移给最早加入的 carol。
      (s, b) = await call(
        'POST',
        '/api/conversations/$groupId/members',
        token: alice.token,
        body: {
          'userIds': [dave.userId],
        },
      );
      expect(s, 200);
      (s, b) = await call(
        'DELETE',
        '/api/conversations/$groupId/members/${alice.userId}',
        token: alice.token,
      );
      expect(s, 200);

      // 新群主 carol 移除 dave，群主保持为 carol。
      (s, b) = await call(
        'DELETE',
        '/api/conversations/$groupId/members/${dave.userId}',
        token: carol.token,
      );
      expect(s, 200);
      expect(
        db.select(
          'SELECT owner_id FROM conversations WHERE id = ?',
          [groupId],
        ).first['owner_id'],
        carol.userId,
      );
      final ownerRoles = db.select(
        "SELECT user_id FROM conversation_members "
        "WHERE conv_id = ? AND role = 'owner'",
        [groupId],
      );
      expect(
        ownerRoles.map((row) => row['user_id']).toList(),
        [carol.userId],
      );
    });
  });

  group('A4 conversation.new 推送与群消息扇出', () {
    test('单聊首次创建推 conversation.new 给非创建者；已存在不重复推', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final aliceClient = await connectAuthed(alice.token);
      final bobClient = await connectAuthed(bob.token);
      // 连接建立后再加好友，避免 presence 帧干扰。
      addFriendship(alice.userId, bob.userId);

      final conv = await createSingle(alice.token, bob.userId);
      final push = await bobClient.expectFrame('conversation.new');
      final pushed = push['d']['conversation'] as Map<String, dynamic>;
      expect(pushed['id'], conv['id']);
      expect(pushed['type'], 'single');
      expect((pushed['peer'] as Map)['id'], alice.userId);

      // 创建者不收推送。
      aliceClient.send('ping', id: 'a1', d: {'ts': 1});
      expect((await aliceClient.expectFrame('pong'))['d']['ts'], 1);

      // 复用已有会话不再推送。
      await createSingle(alice.token, bob.userId);
      bobClient.send('ping', id: 'b1', d: {'ts': 2});
      expect((await bobClient.expectFrame('pong'))['d']['ts'], 2);
    });

    test('建群向每个新成员推 conversation.new（不含创建者）', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final aliceClient = await connectAuthed(alice.token);
      final bobClient = await connectAuthed(bob.token);
      final carolClient = await connectAuthed(carol.token);
      addFriendship(alice.userId, bob.userId);
      addFriendship(alice.userId, carol.userId);

      final group =
          await createGroup(alice.token, '三人群', [bob.userId, carol.userId]);
      for (final client in [bobClient, carolClient]) {
        final push = await client.expectFrame('conversation.new');
        final pushed = push['d']['conversation'] as Map<String, dynamic>;
        expect(pushed['id'], group['id']);
        expect(pushed['type'], 'group');
        expect(pushed['name'], '三人群');
        expect((pushed['memberIds'] as List).toSet(), {
          alice.userId,
          bob.userId,
          carol.userId,
        });
      }
      aliceClient.send('ping', id: 'a1', d: {'ts': 3});
      expect((await aliceClient.expectFrame('pong'))['d']['ts'], 3);
    });

    test('邀请新成员推 conversation.new；退群后被移除者不再收群推送', () async {
      final alice = await register('alice');
      final bob = await register('bob');
      final carol = await register('carol');
      final aliceClient = await connectAuthed(alice.token);
      final bobClient = await connectAuthed(bob.token);
      final carolClient = await connectAuthed(carol.token);
      addFriendship(alice.userId, bob.userId);
      addFriendship(alice.userId, carol.userId);
      final group = await createGroup(alice.token, '测试群', [bob.userId]);
      final groupId = group['id'] as String;
      // 消费建群推送。
      await bobClient.expectFrame('conversation.new');

      // 邀请 carol。
      final (s, _) = await call(
        'POST',
        '/api/conversations/$groupId/members',
        token: alice.token,
        body: {
          'userIds': [carol.userId],
        },
      );
      expect(s, 200);
      final invitePush = await carolClient.expectFrame('conversation.new');
      expect(invitePush['d']['conversation']['id'], groupId);
      // 已有成员 bob 不收推送。
      bobClient.send('ping', id: 'b1', d: {'ts': 4});
      expect((await bobClient.expectFrame('pong'))['d']['ts'], 4);

      // 三端群聊扇出：alice 发，bob + carol 都收到 msg.new。
      final ack = await postMessage(aliceClient, groupId, 'f-1', '大家好');
      expect(ack['d']['seq'], 1);
      for (final client in [bobClient, carolClient]) {
        final frame = await client.expectFrame('msg.new');
        final message = frame['d']['message'] as Map<String, dynamic>;
        expect(message['convId'], groupId);
        expect(message['senderId'], alice.userId);
        expect(message['seq'], 1);
        expect(message['content'], '大家好');
      }

      // carol 退群后不再收到推送。
      final (sd, _) = await call(
        'DELETE',
        '/api/conversations/$groupId/members/${carol.userId}',
        token: carol.token,
      );
      expect(sd, 200);
      await postMessage(aliceClient, groupId, 'f-2', '退群后消息');
      final bobNew = await bobClient.expectFrame('msg.new');
      expect(bobNew['d']['message']['seq'], 2);
      carolClient.send('ping', id: 'c1', d: {'ts': 5});
      expect((await carolClient.expectFrame('pong'))['d']['ts'], 5);
    });
  });
}
