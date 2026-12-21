import 'package:web_socket_channel/web_socket_channel.dart';

import 'frames.dart';

/// 一条已认证的 WS 连接。
class WsConnection {
  WsConnection({
    required this.userId,
    required this.channel,
    required this.connectedAt,
  }) : lastActivityAt = connectedAt;

  final String userId;
  final WebSocketChannel channel;
  final int connectedAt;

  /// 最后一次收到任意帧的时间（毫秒），用于心跳超时判断。
  int lastActivityAt;

  /// 已关闭后不再写入。
  bool closed = false;

  void touch([int? at]) {
    lastActivityAt = at ?? nowMs();
  }

  bool send(String t, {Map<String, dynamic>? d, String? id}) {
    if (closed) return false;
    try {
      channel.sink.add(encodeFrame(t, d: d, id: id));
      return true;
    } catch (_) {
      return false;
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

  Future<void> close(int code, [String? reason]) async {
    if (closed) return;
    closed = true;
    try {
      await channel.sink.close(code, reason);
    } catch (_) {
      // 关闭失败不影响后续清理。
    }
  }
}

/// `userId → 当前在线连接` 映射，单账号只保留最新一条连接。
class ConnectionRegistry {
  final Map<String, WsConnection> _connections = {};

  bool isOnline(String userId) => _connections.containsKey(userId);

  WsConnection? connectionOf(String userId) => _connections[userId];

  Iterable<WsConnection> get all => _connections.values;

  /// 登记新连接并返回该用户此前的旧连接（若有，调用方负责踢下线）。
  WsConnection? register(WsConnection connection) {
    final previous = _connections[connection.userId];
    _connections[connection.userId] = connection;
    return previous;
  }

  /// 仅当 [connection] 仍是该用户当前连接时移除并返回 true。
  bool unregister(WsConnection connection) {
    if (identical(_connections[connection.userId], connection)) {
      _connections.remove(connection.userId);
      return true;
    }
    return false;
  }

  bool sendToUser(
    String userId,
    String t, {
    Map<String, dynamic>? d,
    String? id,
  }) {
    final connection = _connections[userId];
    if (connection == null) return false;
    return connection.send(t, d: d, id: id);
  }

  /// 关闭并清空全部连接。
  Future<void> closeAll({
    int code = WsCloseCodes.normal,
    String reason = 'server shutting down',
  }) async {
    final connections = _connections.values.toList();
    _connections.clear();
    for (final connection in connections) {
      await connection.close(code, reason);
    }
  }
}
