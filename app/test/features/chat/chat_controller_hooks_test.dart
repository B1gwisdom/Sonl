import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/features/chat/chat_controller.dart';
import 'package:sonl/features/chat/chat_message.dart';
import 'package:sonl/features/chat/chat_transport.dart';

class _FakeTransport implements ChatTransport {
  final _events = StreamController<ChatEvent>.broadcast(sync: true);
  final List<ChatMessage> sent = [];
  Completer<ChatAck>? pending;

  @override
  Stream<ChatEvent> get events => _events.stream;

  @override
  Future<ChatAck> send(String convId, ChatMessage message) {
    sent.add(message);
    pending = Completer<ChatAck>();
    return pending!.future;
  }

  @override
  void dispose() {
    unawaited(_events.close());
  }
}

void main() {
  test('ChatController 在发送/确认/失败/重试/接收时触发落库钩子', () async {
    final transport = _FakeTransport();
    final sending = <ChatMessage>[];
    final acked = <(ChatMessage, ChatAck)>[];
    final failed = <ChatMessage>[];
    final received = <ChatMessage>[];
    final controller = ChatController(
      convId: 'conv_1',
      transport: transport,
      onSending: sending.add,
      onAcked: (message, ack) => acked.add((message, ack)),
      onFailed: failed.add,
      onReceived: received.add,
    );

    expect(controller.send('你好'), isTrue);
    expect(sending, hasLength(1));
    expect(sending.single.status, MessageStatus.sending);
    final first = sending.single;

    transport.pending!.complete(
      ChatAck(
        clientMsgId: first.clientMsgId!,
        messageId: 'm1',
        seq: 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(acked, hasLength(1));
    expect(acked.single.$1.status, MessageStatus.sent);
    expect(acked.single.$2.seq, 1);
    expect(controller.messages.single.status, MessageStatus.sent);

    expect(controller.send('会失败'), isTrue);
    expect(sending, hasLength(2));
    transport.pending!.completeError(StateError('断网'));
    await Future<void>.delayed(Duration.zero);
    expect(failed, hasLength(1));
    expect(failed.single.status, MessageStatus.failed);
    expect(controller.messages.last.status, MessageStatus.failed);

    final failedId = failed.single.id;
    controller.retry(failedId);
    expect(sending, hasLength(3));
    expect(sending.last.status, MessageStatus.sending);
    transport.pending!.complete(
      ChatAck(
        clientMsgId: sending.last.clientMsgId!,
        messageId: 'm2',
        seq: 2,
        createdAt: DateTime.fromMillisecondsSinceEpoch(2000),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.messages.last.status, MessageStatus.sent);

    controller.receiveMessage(
      ChatMessage(
        id: 'm3',
        clientMsgId: 'c3',
        content: '对方消息',
        createdAt: DateTime.fromMillisecondsSinceEpoch(3000),
        isMine: false,
      ),
    );
    expect(received, hasLength(1));
    expect(received.single.content, '对方消息');

    controller.dispose();
  });
}
