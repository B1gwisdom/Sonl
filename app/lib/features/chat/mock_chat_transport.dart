import 'dart:async';

import 'chat_message.dart';
import 'chat_transport.dart';
import 'mock_connection_controller.dart';

/// 仅在本机内存中模拟发送、接收和确认。
class MockChatTransport implements ChatTransport {
  MockChatTransport({
    this.delay = const Duration(milliseconds: 700),
    MockConnectionController? connection,
  }) : connection = connection ?? MockConnectionController();

  final Duration delay;

  /// 由此传输实例持有并释放。
  final MockConnectionController connection;
  final _events = StreamController<ChatEvent>.broadcast(sync: true);
  final _acks = <String, ChatAck>{};
  final _pending = <Timer, Completer<void>>{};
  ChatAck? _lastAck;
  bool _failNext = false;
  bool _disposed = false;
  int _seq = 100;
  int _incomingId = 0;

  @override
  Stream<ChatEvent> get events => _events.stream;

  void failNextSend() => _failNext = true;

  @override
  Future<ChatAck> send(String convId, ChatMessage message) async {
    if (_disposed || !connection.isConnected) {
      throw StateError('模拟连接已断开');
    }
    final fail = _failNext;
    _failNext = false;
    final completion = Completer<void>();
    late final Timer timer;
    timer = Timer(delay, () {
      _pending.remove(timer);
      completion.complete();
    });
    _pending[timer] = completion;
    await completion.future;
    if (_disposed || !connection.isConnected) {
      throw StateError('模拟连接已断开');
    }
    if (fail) throw StateError('模拟发送失败');
    final clientId = message.clientMsgId!;
    final ack = _acks.putIfAbsent(
      clientId,
      () => ChatAck(
        clientMsgId: clientId,
        messageId: 'mock-msg-${++_seq}',
        seq: _seq,
        createdAt: DateTime.now(),
      ),
    );
    _lastAck = ack;
    return ack;
  }

  void simulateIncoming({
    String? senderId,
    String? senderNickname,
    String? senderAvatar,
  }) {
    if (_disposed || !connection.isConnected) return;
    final id = 'mock-peer-${++_incomingId}';
    _events.add(
      IncomingMessage(
        ChatMessage(
          id: id,
          serverId: id,
          clientMsgId: id,
          content: '这是模拟收到的对方消息。',
          createdAt: DateTime.now(),
          isMine: false,
          senderId: senderId,
          senderNickname: senderNickname,
          senderAvatar: senderAvatar,
          seq: ++_seq,
        ),
      ),
    );
  }

  bool repeatLastAck() {
    final ack = _lastAck;
    if (_disposed || !connection.isConnected || ack == null) return false;
    _events.add(RepeatedAck(ack));
    return true;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final entry in _pending.entries) {
      entry.key.cancel();
      entry.value.completeError(StateError('模拟传输已关闭'));
    }
    _pending.clear();
    connection.dispose();
    unawaited(_events.close());
  }
}
