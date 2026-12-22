import 'dart:async';
import 'chat_message.dart';
import 'chat_transport.dart';

/// 仅在本机内存中模拟发送、接收和确认。
class MockChatTransport implements ChatTransport {
  MockChatTransport({this.delay = const Duration(milliseconds: 700)});

  final Duration delay;
  final _events = StreamController<ChatEvent>.broadcast(sync: true);
  final _acks = <String, ChatAck>{};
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
    final fail = _failNext;
    _failNext = false;
    await Future<void>.delayed(delay);
    if (_disposed) throw StateError('模拟传输已关闭');
    if (fail) throw StateError('模拟发送失败');
    final clientId = message.clientMsgId!;
    final ack = _acks.putIfAbsent(
        clientId,
        () => ChatAck(
              clientMsgId: clientId,
              messageId: 'mock-msg-${++_seq}',
              seq: _seq,
              createdAt: DateTime.now(),
            ));
    _lastAck = ack;
    return ack;
  }

  void simulateIncoming() {
    if (_disposed) return;
    final id = 'mock-peer-${++_incomingId}';
    _events.add(IncomingMessage(ChatMessage(
      id: id,
      serverId: id,
      clientMsgId: id,
      content: '这是模拟收到的对方消息。',
      createdAt: DateTime.now(),
      isMine: false,
      seq: ++_seq,
    )));
  }

  bool repeatLastAck() {
    final ack = _lastAck;
    if (_disposed || ack == null) return false;
    _events.add(RepeatedAck(ack));
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_events.close());
  }
}
