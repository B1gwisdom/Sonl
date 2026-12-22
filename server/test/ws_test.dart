import 'dart:convert';
import 'dart:io';

import 'package:async/async.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:sonl_server/app.dart';
import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/schema.dart';
import 'package:sonl_server/ws/frames.dart';
import 'package:sonl_server/ws/ws_gateway.dart';

/// 轻量 WS 测试客户端：发送帧信封、按顺序读取服务端帧。
class TestClient {
  TestClient(this.channel) : _queue = StreamQueue<dynamic>(channel.stream);

  final WebSocketChannel channel;
  final StreamQueue<dynamic> _queue;

  static Future<TestClient> connect(int port) async {
    final channel =
        WebSocketChannel.connect(Uri.parse('ws://127.0.0.1:$port/ws'));
    await channel.ready;
    return TestClient(channel);
  }

  void send(String t, {String? id, Map<String, dynamic>? d}) {
    channel.sink.add(jsonEncode({
      't': t,
      if (id != null) 'id': id,
      'd': d ?? const <String, dynamic>{},
    }));
  }

  void sendRaw(Object? raw) {
    channel.sink.add(raw);
  }

  Future<Map<String, dynamic>> nextFrame({
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final dynamic raw = await _queue.next.timeout(timeout);
    return jsonDecode(raw as String) as Map<String, dynamic>;
  }

  /// 断言接下来收到指定类型的帧，并返回其 `d` 与 `id`。
  Future<Map<String, dynamic>> expectFrame(
    String t, {
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final frame = await nextFrame(timeout: timeout);
    expect(frame['t'], t, reason: '收到意外帧：$frame');
    return frame;
  }

  Future<void> close() async {
    try {
      await channel.sink.close(WsCloseCodes.normal);
    } catch (_) {
      // 已关闭。
    }
  }

  /// 读取剩余帧直到服务端关闭连接，并校验关闭码。
  Future<void> expectClosed(int code) async {
    try {
      while (await _queue.hasNext.timeout(const Duration(seconds: 2))) {
        await _queue.next;
      }
    } catch (_) {
      // 连接异常结束，仍以 closeCode 判断。
    }
    expect(channel.closeCode, code);
  }
}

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
  final clients = <TestClient>[];

  Future<void> startApp(WsGatewayOptions options) async {
    await app.dispose();
    await server.close(force: true);
    app = SonlApp(config: config, db: db, wsOptions: options);
    server = await shelf_io.serve(app.handler, '127.0.0.1', 0);
    port = server.port;
  }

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

  Future<TestClient> connectClient() async {
    final client = await TestClient.connect(port);
    clients.add(client);
    return client;
  }

  Future<({String token, String userId})> register(
    String username, {
    String nickname = '测试用户',
  }) async {
    final response = await app.handler(Request(
      'POST',
      Uri.parse('http://localhost:8080/api/auth/register'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'username': username,
        'password': '123456',
        'nickname': nickname,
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

  Future<TestClient> connectAuthed(String token) async {
    final client = await connectClient();
    client.send('auth', id: 'auth-1', d: {'token': token});
    final frame = await client.expectFrame('auth.ok');
    expect(frame['d']['serverTime'], isA<int>());
    return client;
  }

  group('A2 WS 网关', () {
    test('auth 成功返回 auth.ok，且 /api/me 可见 online=true', () async {
      final demo1 = await register('demo1');
      await connectAuthed(demo1.token);

      final response = await app.handler(Request(
        'GET',
        Uri.parse('http://localhost:8080/api/me'),
        headers: {'authorization': 'Bearer ${demo1.token}'},
      ));
      final body =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(response.statusCode, 200);
      expect((body['data'] as Map<String, dynamic>)['online'], true);
    });

    test('auth 帧携带的 id 对应的 auth.ok 包含 userId', () async {
      final demo1 = await register('demo1');
      final client = await connectClient();
      client.send('auth', id: 'req-auth', d: {'token': demo1.token});
      final frame = await client.expectFrame('auth.ok');
      expect(frame['d']['userId'], demo1.userId);
    });

    test('无效 Token 收到 err(AUTH_INVALID) 并以 4001 关闭', () async {
      final client = await connectClient();
      client.send('auth', id: 'bad-auth', d: {'token': 'not-a-valid-jwt'});
      final err = await client.expectFrame('err');
      expect(err['d']['code'], 'AUTH_INVALID');
      expect(err['d']['refId'], 'bad-auth');
      await client.expectClosed(WsCloseCodes.authFailed);
    });

    test('缺少 token 字段同样以 4001 关闭', () async {
      final client = await connectClient();
      client.send('auth', id: 'no-token', d: <String, dynamic>{});
      final err = await client.expectFrame('err');
      expect(err['d']['code'], 'AUTH_INVALID');
      await client.expectClosed(WsCloseCodes.authFailed);
    });

    test('5 秒内未发送 auth 超时关闭（缩短为 150ms）', () async {
      await startApp(const WsGatewayOptions(
        authTimeout: Duration(milliseconds: 150),
        heartbeatInterval: Duration(seconds: 5),
        idleTimeout: Duration(seconds: 5),
      ));
      final client = await connectClient();
      final err = await client.expectFrame('err');
      expect(err['d']['code'], 'AUTH_INVALID');
      await client.expectClosed(WsCloseCodes.authFailed);
    });

    test('未认证时发送非 auth 帧 → err(AUTH_INVALID) + 4001', () async {
      final client = await connectClient();
      client.send('ping', id: 'p1', d: {'ts': 1});
      final err = await client.expectFrame('err');
      expect(err['d']['code'], 'AUTH_INVALID');
      expect(err['d']['refId'], 'p1');
      await client.expectClosed(WsCloseCodes.authFailed);
    });

    test('已认证后重复发送 auth → err(VALIDATION_ERROR)，连接保持可用', () async {
      final demo1 = await register('demo1');
      final client = await connectAuthed(demo1.token);
      client.send('auth', id: 'again', d: {'token': demo1.token});
      final err = await client.expectFrame('err');
      expect(err['d']['code'], 'VALIDATION_ERROR');
      expect(err['d']['refId'], 'again');

      client.send('ping', id: 'p2', d: {'ts': 42});
      final pong = await client.expectFrame('pong');
      expect(pong['d']['ts'], 42);
      expect(pong['id'], 'p2');
    });

    test('ping 原样回传 ts', () async {
      final demo1 = await register('demo1');
      final client = await connectAuthed(demo1.token);
      client.send('ping', d: {'ts': 1766300001234});
      final pong = await client.expectFrame('pong');
      expect(pong['d'], {'ts': 1766300001234});
    });

    test('非法 JSON 帧：已认证连接收到 VALIDATION_ERROR 且不断开', () async {
      final demo1 = await register('demo1');
      final client = await connectAuthed(demo1.token);
      client.sendRaw('{not-json');
      final err = await client.expectFrame('err');
      expect(err['d']['code'], 'VALIDATION_ERROR');
      client.send('ping', d: {'ts': 7});
      final pong = await client.expectFrame('pong');
      expect(pong['d']['ts'], 7);
    });

    test('同账号新连接踢掉旧连接：旧连接收 AUTH_REPLACED + 4002，新连接可用', () async {
      final demo1 = await register('demo1');
      final oldClient = await connectClient();
      oldClient.send('auth', d: {'token': demo1.token});
      await oldClient.expectFrame('auth.ok');

      final newClient = await connectClient();
      newClient.send('auth', d: {'token': demo1.token});
      await newClient.expectFrame('auth.ok');

      final err = await oldClient.expectFrame('err');
      expect(err['d']['code'], 'AUTH_REPLACED');
      await oldClient.expectClosed(WsCloseCodes.replaced);

      newClient.send('ping', d: {'ts': 99});
      final pong = await newClient.expectFrame('pong');
      expect(pong['d']['ts'], 99);

      expect(app.registry.isOnline(demo1.userId), isTrue);
      expect(app.registry.all.length, 1);
    });

    test('同账号重连替换期间不向好友广播离线 presence', () async {
      final demo1 = await register('demo1');
      final demo2 = await register('demo2');
      addFriendship(demo1.userId, demo2.userId);

      final friendClient = await connectAuthed(demo2.token);

      final oldClient = await connectClient();
      oldClient.send('auth', id: 'old-auth', d: {'token': demo1.token});
      await oldClient.expectFrame('auth.ok');
      final online = await friendClient.expectFrame('presence');
      expect(online['d']['online'], true);

      final newClient = await connectClient();
      newClient.send('auth', id: 'new-auth', d: {'token': demo1.token});
      await newClient.expectFrame('auth.ok');
      final replaced = await oldClient.expectFrame('err');
      expect(replaced['d']['code'], 'AUTH_REPLACED');
      await oldClient.expectClosed(WsCloseCodes.replaced);

      // 重连可再次广播 online=true，但不应出现 online=false。
      friendClient.send('ping', id: 'replacement-check', d: {'ts': 123});
      final seen = <Map<String, dynamic>>[];
      while (true) {
        final frame = await friendClient.nextFrame();
        if (frame['t'] == 'pong') {
          expect(frame['id'], 'replacement-check');
          break;
        }
        seen.add(frame);
      }
      expect(
        seen.where(
          (frame) => frame['t'] == 'presence' && frame['d']['online'] == false,
        ),
        isEmpty,
      );
    });

    test('心跳超时：超过 idleTimeout 未收到任何帧 → 4003 关闭', () async {
      await startApp(const WsGatewayOptions(
        authTimeout: Duration(seconds: 5),
        heartbeatInterval: Duration(milliseconds: 40),
        idleTimeout: Duration(milliseconds: 200),
      ));
      final demo1 = await register('demo1');
      final client = await connectAuthed(demo1.token);
      await client.expectClosed(WsCloseCodes.heartbeatTimeout);
      expect(app.registry.isOnline(demo1.userId), isFalse);
    });

    test('ping 会刷新心跳，连接不在 idleTimeout 时被回收', () async {
      await startApp(const WsGatewayOptions(
        authTimeout: Duration(seconds: 5),
        heartbeatInterval: Duration(milliseconds: 30),
        idleTimeout: Duration(milliseconds: 250),
      ));
      final demo1 = await register('demo1');
      final client = await connectAuthed(demo1.token);

      // 在超时前持续 ping，连接应保持。
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        client.send('ping', d: {'ts': i});
        final pong = await client.expectFrame('pong');
        expect(pong['d']['ts'], i);
      }
      expect(app.registry.isOnline(demo1.userId), isTrue);

      // 停止 ping 后最终被回收。
      await client.expectClosed(WsCloseCodes.heartbeatTimeout);
    });

    test('friend 上下线向好友广播 presence', () async {
      final demo1 = await register('demo1');
      final demo2 = await register('demo2');
      addFriendship(demo1.userId, demo2.userId);

      final client2 = await connectAuthed(demo2.token);

      final client1 = await connectAuthed(demo1.token);
      final online = await client2.expectFrame('presence');
      expect(online['d']['userId'], demo1.userId);
      expect(online['d']['online'], true);
      expect(online['d']['lastSeenAt'], isA<int>());

      await client1.close();
      final offline = await client2.expectFrame('presence');
      expect(offline['d']['userId'], demo1.userId);
      expect(offline['d']['online'], false);
      expect(offline['d']['lastSeenAt'], isA<int>());
    });
  });
}
