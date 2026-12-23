import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'ws_frame.dart';
import 'ws_socket.dart';

/// WS 连接状态机。
enum WsConnectionStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
  unauthorized,
}

@immutable
class WsClientState {
  const WsClientState({
    required this.status,
    this.attempt = 0,
    this.error,
    this.closeCode,
  });

  const WsClientState.disconnected()
    : this(status: WsConnectionStatus.disconnected);

  final WsConnectionStatus status;

  /// 当前连续重连次数；连接成功后归零。
  final int attempt;
  final String? error;
  final int? closeCode;

  bool get isConnected => status == WsConnectionStatus.connected;

  @override
  bool operator ==(Object other) {
    return other is WsClientState &&
        other.status == status &&
        other.attempt == attempt &&
        other.error == error &&
        other.closeCode == closeCode;
  }

  @override
  int get hashCode => Object.hash(status, attempt, error, closeCode);

  @override
  String toString() {
    return 'WsClientState($status, attempt: $attempt, error: $error, '
        'closeCode: $closeCode)';
  }
}

/// 协议 §4 的 WS 客户端：认证、20s 心跳、断线 1/2/4/8s 指数退避重连、帧分发。
class WsClient extends ChangeNotifier {
  WsClient({
    required this.wsUrl,
    required this.tokenProvider,
    WsConnector? connector,
    this.heartbeatInterval = const Duration(seconds: 20),
    this.reconnectDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
    ],
    this.authTimeout = const Duration(seconds: 5),
    DateTime Function()? now,
  }) : _connector = connector ?? connectWebSocket,
       _now = now ?? DateTime.now;

  final String wsUrl;
  final Future<String?> Function() tokenProvider;
  final WsConnector _connector;
  final Duration heartbeatInterval;
  final List<Duration> reconnectDelays;
  final Duration authTimeout;
  final DateTime Function() _now;

  final _stateController = StreamController<WsClientState>.broadcast();
  final _frameController = StreamController<WsFrame>.broadcast();

  WsClientState _state = const WsClientState.disconnected();
  WsSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _heartbeatTimer;
  Timer? _authTimer;
  Timer? _reconnectTimer;
  int _generation = 0;
  int _requestCounter = 0;
  bool _manualDisconnect = false;
  bool _disposed = false;

  WsClientState get state => _state;

  /// 状态流：订阅时先收到当前状态，随后收到每次变化。
  Stream<WsClientState> get states async* {
    yield _state;
    yield* _stateController.stream;
  }

  /// 连接收到的所有合法协议帧（含 `auth.ok` / `err` / `pong` 等）。
  Stream<WsFrame> get frames => _frameController.stream;

  /// 生成请求帧 `id`，用于 `err.refId` 关联。
  String nextRequestId() {
    _requestCounter++;
    return 'c_${_now().millisecondsSinceEpoch}_$_requestCounter';
  }

  /// 发起连接并完成认证；重复调用会替换当前连接。
  Future<void> connect() async {
    if (_disposed) return;
    _manualDisconnect = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _open(attempt: 0);
  }

  /// 主动断开，不触发自动重连。
  void disconnect() {
    if (_disposed) return;
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _generation++;
    _teardownSocket();
    _setState(const WsClientState.disconnected());
  }

  /// 发送一帧；未连接时（除认证帧）返回 false。
  bool sendFrame(WsFrame frame) {
    if (_disposed) return false;
    final socket = _socket;
    if (socket == null) return false;
    if (!_state.isConnected && frame.type != 'auth') return false;
    return _sendRaw(socket, frame);
  }

  Future<void> _open({required int attempt}) async {
    if (_disposed || _manualDisconnect) return;
    final gen = ++_generation;
    _teardownSocket();
    _setState(
      WsClientState(
        status: attempt == 0
            ? WsConnectionStatus.connecting
            : WsConnectionStatus.reconnecting,
        attempt: attempt,
      ),
    );

    String? token;
    try {
      token = await tokenProvider();
    } catch (_) {
      token = null;
    }
    if (_disposed || _manualDisconnect || gen != _generation) return;
    if (token == null || token.isEmpty) {
      _setState(
        const WsClientState(
          status: WsConnectionStatus.unauthorized,
          error: 'AUTH_INVALID',
        ),
      );
      return;
    }

    final WsSocket socket;
    try {
      socket = _connector(Uri.parse(wsUrl));
    } catch (error) {
      _scheduleReconnect(gen, attempt, error);
      return;
    }
    _socket = socket;
    _subscription = socket.stream.listen(
      (data) => _onData(gen, data),
      onError: (Object error, StackTrace _) =>
          _onSocketError(gen, attempt, error),
      onDone: () => _onSocketDone(gen, attempt),
      cancelOnError: false,
    );
    try {
      await socket.ready;
    } catch (error) {
      _onSocketError(gen, attempt, error);
      return;
    }
    if (_disposed || _manualDisconnect || gen != _generation) return;

    final sent = _sendRaw(
      socket,
      WsFrame(
        type: 'auth',
        id: nextRequestId(),
        data: <String, dynamic>{'token': token},
      ),
    );
    if (!sent) {
      _onSocketError(gen, attempt, StateError('发送认证帧失败'));
      return;
    }
    _authTimer?.cancel();
    _authTimer = Timer(authTimeout, () {
      if (_disposed || gen != _generation) return;
      if (_state.status == WsConnectionStatus.connected) return;
      _scheduleReconnect(gen, attempt, TimeoutException('认证超时'));
    });
  }

  void _onData(int gen, Object? raw) {
    if (_disposed || gen != _generation) return;
    final frame = WsFrame.tryParse(raw);
    if (frame == null) return;
    switch (frame.type) {
      case 'auth.ok':
        _authTimer?.cancel();
        _authTimer = null;
        _setState(
          const WsClientState(status: WsConnectionStatus.connected),
        );
        _startHeartbeat(gen);
        _emitFrame(frame);
      case 'err':
        _emitFrame(frame);
        final code = frame.data['code'];
        if (code == 'AUTH_INVALID') {
          _markUnauthorized('AUTH_INVALID', 4001);
        } else if (code == 'AUTH_REPLACED') {
          _markUnauthorized('AUTH_REPLACED', 4002);
        }
      default:
        _emitFrame(frame);
    }
  }

  void _onSocketError(int gen, int attempt, Object error) {
    if (_disposed || gen != _generation) return;
    final code = _socket?.closeCode;
    if (code == 4001) {
      _markUnauthorized('AUTH_INVALID', 4001);
      return;
    }
    if (code == 4002) {
      _markUnauthorized('AUTH_REPLACED', 4002);
      return;
    }
    _scheduleReconnect(gen, attempt, error);
  }

  void _onSocketDone(int gen, int attempt) {
    if (_disposed || gen != _generation || _manualDisconnect) return;
    if (_state.status == WsConnectionStatus.unauthorized) return;
    final code = _socket?.closeCode;
    if (code == 4001) {
      _markUnauthorized('AUTH_INVALID', 4001);
      return;
    }
    if (code == 4002) {
      _markUnauthorized('AUTH_REPLACED', 4002);
      return;
    }
    _scheduleReconnect(gen, attempt, StateError('连接已断开'));
  }

  void _markUnauthorized(String reason, int closeCode) {
    _generation++;
    _teardownSocket();
    _setState(
      WsClientState(
        status: WsConnectionStatus.unauthorized,
        error: reason,
        closeCode: closeCode,
      ),
    );
  }

  void _scheduleReconnect(int gen, int attempt, Object error) {
    if (_disposed || gen != _generation || _manualDisconnect) return;
    _generation++;
    _teardownSocket();
    if (reconnectDelays.isEmpty) {
      _setState(
        WsClientState(
          status: WsConnectionStatus.disconnected,
          attempt: attempt + 1,
          error: error.toString(),
        ),
      );
      return;
    }
    final nextAttempt = attempt + 1;
    final index = min(nextAttempt - 1, reconnectDelays.length - 1);
    final delay = reconnectDelays[index];
    _setState(
      WsClientState(
        status: WsConnectionStatus.reconnecting,
        attempt: nextAttempt,
        error: error.toString(),
      ),
    );
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      if (_disposed || _manualDisconnect) return;
      if (_state.status != WsConnectionStatus.reconnecting) return;
      unawaited(_open(attempt: nextAttempt));
    });
  }

  void _startHeartbeat(int gen) {
    _heartbeatTimer?.cancel();
    if (heartbeatInterval <= Duration.zero) return;
    _heartbeatTimer = Timer.periodic(heartbeatInterval, (_) {
      if (_disposed || gen != _generation) return;
      if (_state.status != WsConnectionStatus.connected) return;
      final now = _now().millisecondsSinceEpoch;
      sendFrame(
        WsFrame(
          type: 'ping',
          ts: now,
          data: <String, dynamic>{'ts': now},
        ),
      );
    });
  }

  bool _sendRaw(WsSocket socket, WsFrame frame) {
    try {
      socket.send(frame.encode());
      return true;
    } catch (_) {
      return false;
    }
  }

  void _emitFrame(WsFrame frame) {
    if (!_frameController.isClosed) _frameController.add(frame);
  }

  void _teardownSocket() {
    _authTimer?.cancel();
    _authTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    final socket = _socket;
    _socket = null;
    if (socket != null) unawaited(socket.close());
  }

  void _setState(WsClientState next) {
    if (_disposed || _state == next) return;
    _state = next;
    if (!_stateController.isClosed) _stateController.add(next);
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _generation++;
    _teardownSocket();
    unawaited(_stateController.close());
    unawaited(_frameController.close());
    super.dispose();
  }
}
