import 'dart:convert';

import 'package:async/async.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:sonl_server/ws/frames.dart';

/// 轻量 WS 测试客户端：发送帧信封、按顺序读取服务端帧。
class WsTestClient {
  WsTestClient(this.channel) : _queue = StreamQueue<dynamic>(channel.stream);

  final WebSocketChannel channel;
  final StreamQueue<dynamic> _queue;

  static Future<WsTestClient> connect(int port) async {
    final channel =
        WebSocketChannel.connect(Uri.parse('ws://127.0.0.1:$port/ws'));
    await channel.ready;
    return WsTestClient(channel);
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
