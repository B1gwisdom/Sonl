import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/core/ws/ws_client.dart';
import 'package:sonl/core/ws/ws_frame.dart';
import 'package:sonl/core/ws/ws_socket.dart';

class _FakeWsSocket implements WsSocket {
  _FakeWsSocket({bool autoReady = true}) {
    if (autoReady) _ready.complete();
  }

  final Completer<void> _ready = Completer<void>();
  final _incoming = StreamController<dynamic>();
  final List<String> sent = [];
  bool closed = false;
  int? _closeCode;
  String? _closeReason;

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  Future<void> get ready => _ready.future;

  @override
  int? get closeCode => _closeCode;

  @override
  String? get closeReason => _closeReason;

  @override
  void send(String data) => sent.add(data);

  void push(Object data) {
    if (!_incoming.isClosed) _incoming.add(data);
  }

  /// 模拟服务端主动关闭（带关闭码）。
  Future<void> serverClose([int? code, String? reason]) async {
    _closeCode = code;
    _closeReason = reason;
    closed = true;
    if (!_incoming.isClosed) await _incoming.close();
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    if (_incoming.isClosed) return;
    _closeCode ??= code;
    _closeReason ??= reason;
    closed = true;
    await _incoming.close();
  }
}

Map<String, dynamic> _authOk() {
  return <String, dynamic>{
    't': 'auth.ok',
    'd': <String, dynamic>{'userId': 'usr_1', 'serverTime': 1},
  };
}

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('等待条件超时');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('连接发送 auth，auth.ok 后进入已连接并按间隔心跳', () async {
    final sockets = <_FakeWsSocket>[];
    final client = WsClient(
      wsUrl: 'ws://localhost:8080/ws',
      tokenProvider: () async => 'jwt-1',
      connector: (_) {
        final socket = _FakeWsSocket();
        sockets.add(socket);
        return socket;
      },
      heartbeatInterval: const Duration(milliseconds: 25),
    );
    final frames = <WsFrame>[];
    final framesSub = client.frames.listen(frames.add);
    final states = <WsClientState>[];
    final statesSub = client.states.listen(states.add);
    await Future<void>.delayed(Duration.zero);

    await client.connect();
    expect(sockets, hasLength(1));
    final auth =
        jsonDecode(sockets.single.sent.single) as Map<String, dynamic>;
    expect(auth['t'], 'auth');
    expect((auth['d'] as Map<String, dynamic>)['token'], 'jwt-1');
    expect(client.state.status, WsConnectionStatus.connecting);

    sockets.single.push(jsonEncode(_authOk()));
    await _waitFor(() => client.state.isConnected);
    expect(client.state.attempt, 0);
    expect(states.first.status, WsConnectionStatus.disconnected);
    expect(
      states.any((state) => state.status == WsConnectionStatus.connected),
      isTrue,
    );
    expect(frames.single.type, 'auth.ok');

    await _waitFor(() => sockets.single.sent.length >= 3);
    final ping = jsonDecode(sockets.single.sent[1]) as Map<String, dynamic>;
    expect(ping['t'], 'ping');
    expect((ping['d'] as Map<String, dynamic>)['ts'], isA<int>());

    client.disconnect();
    expect(client.state.status, WsConnectionStatus.disconnected);
    expect(sockets.single.closed, isTrue);

    await statesSub.cancel();
    await framesSub.cancel();
    client.dispose();
  });

  test('err AUTH_INVALID 进入未认证且不再重连', () async {
    var connectorCalls = 0;
    late _FakeWsSocket socket;
    final client = WsClient(
      wsUrl: 'ws://localhost:8080/ws',
      tokenProvider: () async => 'bad-token',
      connector: (_) {
        connectorCalls++;
        socket = _FakeWsSocket();
        return socket;
      },
      reconnectDelays: const [Duration(milliseconds: 15)],
    );
    await client.connect();
    socket.push(
      jsonEncode(<String, dynamic>{
        't': 'err',
        'd': <String, dynamic>{
          'code': 'AUTH_INVALID',
          'message': '登录已失效',
        },
      }),
    );
    await _waitFor(
      () => client.state.status == WsConnectionStatus.unauthorized,
    );
    expect(client.state.error, 'AUTH_INVALID');
    expect(client.state.closeCode, 4001);

    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(connectorCalls, 1);
    expect(client.state.status, WsConnectionStatus.unauthorized);
    client.dispose();
  });

  test('已连接后服务端以 4002 关闭视为被顶替且不重连', () async {
    var connectorCalls = 0;
    late _FakeWsSocket socket;
    final client = WsClient(
      wsUrl: 'ws://localhost:8080/ws',
      tokenProvider: () async => 'jwt-1',
      connector: (_) {
        connectorCalls++;
        socket = _FakeWsSocket();
        return socket;
      },
      heartbeatInterval: Duration.zero,
      reconnectDelays: const [Duration(milliseconds: 15)],
    );
    await client.connect();
    socket.push(jsonEncode(_authOk()));
    await _waitFor(() => client.state.isConnected);

    await socket.serverClose(4002, 'replaced');
    await _waitFor(
      () => client.state.status == WsConnectionStatus.unauthorized,
    );
    expect(client.state.error, 'AUTH_REPLACED');
    expect(client.state.closeCode, 4002);

    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(connectorCalls, 1);
    client.dispose();
  });

  test('断线后按退避间隔重连并在 auth.ok 后归零', () async {
    final sockets = <_FakeWsSocket>[];
    final client = WsClient(
      wsUrl: 'ws://localhost:8080/ws',
      tokenProvider: () async => 'jwt-1',
      connector: (_) {
        final socket = _FakeWsSocket();
        sockets.add(socket);
        if (sockets.length >= 2 && sockets.length <= 3) {
          unawaited(Future<void>.microtask(() => socket.serverClose(1006)));
        }
        return socket;
      },
      heartbeatInterval: Duration.zero,
      reconnectDelays: const [
        Duration(milliseconds: 20),
        Duration(milliseconds: 40),
        Duration(milliseconds: 80),
      ],
    );
    final states = <WsClientState>[];
    final statesSub = client.states.listen(states.add);
    await Future<void>.delayed(Duration.zero);

    await client.connect();
    sockets.first.push(jsonEncode(_authOk()));
    await _waitFor(() => client.state.isConnected);

    final start = DateTime.now();
    await sockets.first.serverClose(1006);
    await _waitFor(
      () => sockets.length >= 4,
      timeout: const Duration(seconds: 3),
    );
    final elapsed = DateTime.now().difference(start);
    sockets[3].push(jsonEncode(_authOk()));
    await _waitFor(() => client.state.isConnected);

    expect(client.state.attempt, 0);
    expect(sockets, hasLength(4));
    final attempts = states
        .where((state) => state.status == WsConnectionStatus.reconnecting)
        .map((state) => state.attempt)
        .toList();
    expect(attempts, containsAllInOrder([1, 2, 3]));
    expect(elapsed, greaterThanOrEqualTo(const Duration(milliseconds: 120)));

    await statesSub.cancel();
    client.dispose();
  });

  test('未连接时 sendFrame 返回 false，手动断开后不再重连', () async {
    final sockets = <_FakeWsSocket>[];
    var connectorCalls = 0;
    final client = WsClient(
      wsUrl: 'ws://localhost:8080/ws',
      tokenProvider: () async => 'jwt-1',
      connector: (_) {
        connectorCalls++;
        final socket = _FakeWsSocket();
        sockets.add(socket);
        return socket;
      },
      heartbeatInterval: Duration.zero,
      reconnectDelays: const [Duration(milliseconds: 40)],
    );

    expect(client.sendFrame(const WsFrame(type: 'ping')), isFalse);
    await client.connect();
    sockets.first.push(jsonEncode(_authOk()));
    await _waitFor(() => client.state.isConnected);
    expect(
      client.sendFrame(
        const WsFrame(
          type: 'ping',
          id: 'r1',
          data: <String, dynamic>{'ts': 1},
        ),
      ),
      isTrue,
    );
    expect(sockets.first.sent.last, contains('"t":"ping"'));

    await sockets.first.serverClose(1006);
    await _waitFor(
      () => client.state.status == WsConnectionStatus.reconnecting,
    );
    client.disconnect();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(client.state.status, WsConnectionStatus.disconnected);
    expect(connectorCalls, 1);
    client.dispose();
  });

  test('无 Token 时不发起连接并标记未认证', () async {
    var connectorCalls = 0;
    final client = WsClient(
      wsUrl: 'ws://localhost:8080/ws',
      tokenProvider: () async => null,
      connector: (_) {
        connectorCalls++;
        return _FakeWsSocket();
      },
    );
    await client.connect();
    expect(connectorCalls, 0);
    expect(client.state.status, WsConnectionStatus.unauthorized);
    client.dispose();
  });
}
