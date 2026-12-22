import 'dart:async';

import 'package:shelf/shelf.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../http/api_exception.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import 'connection_registry.dart';
import 'frames.dart';
import 'handlers/message_handler.dart';
import 'handlers/read_handler.dart';

/// WS 网关的时间参数，测试中可缩短以加速超时用例。
class WsGatewayOptions {
  const WsGatewayOptions({
    this.authTimeout = const Duration(seconds: 5),
    this.heartbeatInterval = const Duration(seconds: 10),
    this.idleTimeout = const Duration(seconds: 60),
  });

  /// 连接后未收到 `auth` 的容忍时长。
  final Duration authTimeout;

  /// 心跳扫描周期。
  final Duration heartbeatInterval;

  /// 最后一次收到任意帧后的空闲超时。
  final Duration idleTimeout;
}

/// WebSocket 网关：`/ws` 握手、首帧 `auth`、心跳与单连接替换（docs/protocol.md §4.2）。
class WsGateway {
  WsGateway({
    required this.db,
    required this.authService,
    required this.registry,
    this.options = const WsGatewayOptions(),
    this.messageHandler,
    this.readHandler,
  });

  final Database db;
  final AuthService authService;
  final ConnectionRegistry registry;
  final WsGatewayOptions options;
  final MessageHandler? messageHandler;
  final ReadHandler? readHandler;

  Timer? _sweepTimer;
  bool _disposed = false;

  /// 已处理过"断开后清理"的连接，避免重复广播离线。
  final Set<WsConnection> _finalized = {};

  Handler get handler => webSocketHandler(_onConnection);

  /// 关闭所有连接并停止心跳扫描。
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _sweepTimer?.cancel();
    _sweepTimer = null;
    for (final connection in registry.all.toList()) {
      _finalized.add(connection);
    }
    await registry.closeAll();
  }

  void _ensureSweepTimer() {
    _sweepTimer ??= Timer.periodic(options.heartbeatInterval, (_) {
      _sweepIdleConnections();
    });
  }

  void _onConnection(WebSocketChannel channel, String? protocol) {
    if (_disposed) {
      channel.sink.close(WsCloseCodes.normal, 'server shutting down');
      return;
    }
    _ensureSweepTimer();

    var closed = false;
    WsConnection? connection;
    Timer? authTimer;

    void closeSocket(int code, String reason) {
      if (closed) return;
      closed = true;
      authTimer?.cancel();
      try {
        channel.sink.close(code, reason);
      } catch (_) {
        // 连接已断开，忽略。
      }
    }

    void sendRaw(String t, {Map<String, dynamic>? d, String? id}) {
      if (closed) return;
      try {
        channel.sink.add(encodeFrame(t, d: d, id: id));
      } catch (_) {
        // 连接已不可写，忽略。
      }
    }

    void sendError(String code, String message, {String? refId}) {
      if (closed) return;
      try {
        channel.sink.add(encodeErrorFrame(code, message, refId: refId));
      } catch (_) {
        // 连接已不可写，忽略。
      }
    }

    void failAuth(String message, {String? refId}) {
      if (closed) return;
      sendError('AUTH_INVALID', message, refId: refId);
      closeSocket(WsCloseCodes.authFailed, 'auth failed');
    }

    // 统一在这里做断开后的收尾，重复调用安全。
    void finalize([WsConnection? conn]) {
      final target = conn ?? connection;
      if (target != null) _finalizeConnection(target);
    }

    // 5 秒内未完成认证 → AUTH_INVALID + 4001。
    authTimer = Timer(options.authTimeout, () {
      if (connection == null && !closed) {
        failAuth('认证超时');
      }
    });

    channel.stream.listen(
      (raw) {
        if (closed) return;
        final now = nowMs();
        connection?.touch(now);

        final frame = WsFrame.tryParse(raw);
        if (frame == null) {
          if (connection == null) {
            failAuth('帧格式错误');
          } else {
            sendError('VALIDATION_ERROR', '帧格式错误');
          }
          return;
        }

        // ---------- 未认证阶段 ----------
        if (connection == null) {
          if (frame.t != 'auth') {
            failAuth('请先发送 auth 认证', refId: frame.id);
            return;
          }
          final token = frame.d['token'];
          if (token is! String || token.isEmpty) {
            failAuth('Token 无效', refId: frame.id);
            return;
          }
          final User user;
          try {
            user = authService.authenticate(token);
          } on ApiException catch (error) {
            failAuth(error.message, refId: frame.id);
            return;
          }

          authTimer?.cancel();
          authTimer = null;

          final newConnection = WsConnection(
            userId: user.id,
            channel: channel,
            connectedAt: now,
          );

          // 同账号旧连接：先发 err(AUTH_REPLACED) 并以 4002 关闭，再登记新连接。
          final previous = registry.connectionOf(user.id);
          if (previous != null && !identical(previous, newConnection)) {
            previous.sendError('AUTH_REPLACED', '账号已在其他设备登录');
            unawaited(previous.close(WsCloseCodes.replaced, 'replaced'));
            finalize(previous);
          }

          connection = newConnection;
          registry.register(newConnection);

          db.execute(
            'UPDATE users SET last_seen_at = ? WHERE id = ?',
            [now, user.id],
          );
          sendRaw('auth.ok', d: {'userId': user.id, 'serverTime': now});
          _broadcastPresence(user.id, online: true, lastSeenAt: now);
          return;
        }

        // ---------- 已认证阶段 ----------
        switch (frame.t) {
          case 'auth':
            sendError('VALIDATION_ERROR', '已认证，无需重复发送 auth',
                refId: frame.id);
          case 'ping':
            sendRaw('pong', d: {'ts': frame.d['ts']}, id: frame.id);
          case 'msg.send':
            if (messageHandler == null) {
              sendError('VALIDATION_ERROR', '暂不支持的帧类型：${frame.t}',
                  refId: frame.id);
            } else {
              messageHandler!.handleSend(connection!, frame);
            }
          case 'msg.read':
            if (readHandler == null) {
              sendError('VALIDATION_ERROR', '暂不支持的帧类型：${frame.t}',
                  refId: frame.id);
            } else {
              readHandler!.handleRead(connection!, frame);
            }
          default:
            sendError('VALIDATION_ERROR', '暂不支持的帧类型：${frame.t}',
                refId: frame.id);
        }
      },
      onDone: () {
        authTimer?.cancel();
        connection?.closed = true;
        finalize();
        closed = true;
      },
      onError: (_) {
        authTimer?.cancel();
        connection?.closed = true;
        finalize();
        closed = true;
      },
      cancelOnError: true,
    );
  }

  /// 回收超过 [WsGatewayOptions.idleTimeout] 未收到任何帧的连接（close 4003）。
  void _sweepIdleConnections() {
    if (_disposed) return;
    final cutoff = nowMs() - options.idleTimeout.inMilliseconds;
    for (final connection in registry.all.toList()) {
      if (connection.closed) continue;
      if (connection.lastActivityAt <= cutoff) {
        unawaited(connection.close(WsCloseCodes.heartbeatTimeout, 'heartbeat timeout'));
        _finalizeConnection(connection);
      }
    }
  }

  /// 断开收尾：仅当连接仍是该用户当前连接时移除并广播离线，重复调用安全。
  void _finalizeConnection(WsConnection connection) {
    if (!_finalized.add(connection)) return;
    connection.closed = true;
    final removed = registry.unregister(connection);
    if (removed) {
      final ts = nowMs();
      db.execute(
        'UPDATE users SET last_seen_at = ? WHERE id = ?',
        [ts, connection.userId],
      );
      _broadcastPresence(connection.userId, online: false, lastSeenAt: ts);
    }
  }

  /// 向该用户的好友中在线者广播上下线状态。
  void _broadcastPresence(
    String userId, {
    required bool online,
    required int lastSeenAt,
  }) {
    final rows = db.select(
      'SELECT friend_id FROM friendships WHERE user_id = ?',
      [userId],
    );
    for (final row in rows) {
      final friendId = row['friend_id'] as String?;
      if (friendId == null) continue;
      registry.sendToUser(friendId, 'presence', d: {
        'userId': userId,
        'online': online,
        'lastSeenAt': lastSeenAt,
      });
    }
  }
}
