import 'package:web_socket_channel/web_socket_channel.dart';

/// 对底层 WebSocket 的最小抽象，便于测试替换为内存实现。
abstract interface class WsSocket {
  Stream<dynamic> get stream;
  Future<void> get ready;
  void send(String data);
  Future<void> close([int? code, String? reason]);
  int? get closeCode;
  String? get closeReason;
}

typedef WsConnector = WsSocket Function(Uri uri);

/// 生产实现：包装 `web_socket_channel`。
class WebSocketChannelSocket implements WsSocket {
  WebSocketChannelSocket(this._channel);

  final WebSocketChannel _channel;

  @override
  Stream<dynamic> get stream => _channel.stream;

  @override
  Future<void> get ready => _channel.ready;

  @override
  void send(String data) => _channel.sink.add(data);

  @override
  Future<void> close([int? code, String? reason]) async {
    await _channel.sink.close(code, reason);
  }

  @override
  int? get closeCode => _channel.closeCode;

  @override
  String? get closeReason => _channel.closeReason;
}

/// 默认连接器：连接 `ws(s)://<host>:8080/ws`。
WsSocket connectWebSocket(Uri uri) {
  return WebSocketChannelSocket(WebSocketChannel.connect(uri));
}
