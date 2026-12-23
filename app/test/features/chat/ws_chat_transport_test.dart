import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/core/ws/ws_client.dart';
import 'package:sonl/core/ws/ws_socket.dart';
import 'package:sonl/data/models/conversation.dart';
import 'package:sonl/data/models/message.dart';
import 'package:sonl/data/repositories/conversation_repository.dart';
import 'package:sonl/features/chat/chat_history_sync.dart';
import 'package:sonl/features/chat/chat_message.dart';
import 'package:sonl/features/chat/chat_transport.dart';
import 'package:sonl/features/chat/ws_chat_transport.dart';

class _FakeWsSocket implements WsSocket {
  final _ready = Completer<void>()..complete();
  final _incoming = StreamController<dynamic>();
  final List<String> sent = [];
  bool closed = false;

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  Future<void> get ready => _ready.future;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  void send(String data) => sent.add(data);

  @override
  Future<void> close([int? code, String? reason]) async {
    if (_incoming.isClosed) return;
    closed = true;
    await _incoming.close();
  }

  void push(Map<String, dynamic> frame) {
    if (!_incoming.isClosed) _incoming.add(jsonEncode(frame));
  }

  Future<void> serverClose([int? code]) async {
    if (!_incoming.isClosed) await _incoming.close();
  }
}

Future<void> _waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('等待条件超时');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _Harness {
  _Harness() {
    client = WsClient(
      wsUrl: 'ws://localhost:8080/ws',
      tokenProvider: () async => 'jwt',
      connector: (_) {
        final socket = _FakeWsSocket();
        sockets.add(socket);
        socketRef = socket;
        return socket;
      },
      heartbeatInterval: Duration.zero,
      reconnectDelays: const [Duration(milliseconds: 20)],
    );
  }

  late final WsClient client;
  final List<_FakeWsSocket> sockets = [];
  late _FakeWsSocket socketRef;

  Future<void> connect() async {
    await client.connect();
    socketRef.push(<String, dynamic>{
      't': 'auth.ok',
      'd': <String, dynamic>{'userId': 'usr_me', 'serverTime': 1},
    });
    await _waitFor(() => client.state.isConnected);
  }

  void dispose() {
    client.dispose();
  }
}

ChatMessage _mine(String id) {
  return ChatMessage(
    id: id,
    clientMsgId: id,
    content: '你好',
    createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
    isMine: true,
    status: MessageStatus.sending,
  );
}

class _PagedConversationRepository implements ConversationRepository {
  _PagedConversationRepository(this.pages);

  final List<List<Message>> pages;
  final List<int> afterSeqs = [];

  @override
  Future<List<Message>> listMessages(
    String convId, {
    int? beforeSeq,
    int? afterSeq,
    int limit = 30,
  }) async {
    afterSeqs.add(afterSeq ?? -1);
    final index = afterSeqs.length - 1;
    return index < pages.length ? pages[index] : const [];
  }

  @override
  Future<List<Conversation>> listConversations() async => const [];

  @override
  Future<List<Conversation>> listGroups() async => const [];

  @override
  Future<Conversation> createSingleConversation(String peerId) =>
      throw UnimplementedError();

  @override
  Future<Conversation> createGroupConversation({
    required String name,
    required List<String> memberIds,
  }) => throw UnimplementedError();

  @override
  Future<Conversation> addMembers(String convId, List<String> userIds) =>
      throw UnimplementedError();

  @override
  Future<void> removeMember(String convId, String userId) async {}

  @override
  Future<void> markRead(String convId, int seq) async {}
}

void main() {
  test('发送 msg.send 并收到 msg.ack 后返回确认，重复确认进入事件流', () async {
    final harness = _Harness();
    await harness.connect();
    final transport = WsChatTransport(
      client: harness.client,
      convId: 'conv_1',
      currentUserId: 'usr_me',
    );
    final events = <ChatEvent>[];
    final sub = transport.events.listen(events.add);

    final future = transport.send('conv_1', _mine('c1'));
    await _waitFor(() => harness.socketRef.sent.length >= 2);
    final sent = jsonDecode(harness.socketRef.sent.last) as Map<String, dynamic>;
    expect(sent['t'], 'msg.send');
    final requestId = sent['id'] as String;
    final data = sent['d'] as Map<String, dynamic>;
    expect(data['clientMsgId'], 'c1');
    expect(data['convId'], 'conv_1');
    expect(data['content'], '你好');

    harness.socketRef.push(<String, dynamic>{
      't': 'msg.ack',
      'id': requestId,
      'd': <String, dynamic>{
        'clientMsgId': 'c1',
        'msgId': 'msg_1',
        'convId': 'conv_1',
        'seq': 7,
        'createdAt': 2000,
      },
    });
    final ack = await future;
    expect(ack.clientMsgId, 'c1');
    expect(ack.messageId, 'msg_1');
    expect(ack.seq, 7);
    expect(ack.createdAt.millisecondsSinceEpoch, 2000);
    expect(transport.lastSeq, 7);

    harness.socketRef.push(<String, dynamic>{
      't': 'msg.ack',
      'id': requestId,
      'd': <String, dynamic>{
        'clientMsgId': 'c1',
        'msgId': 'msg_1',
        'convId': 'conv_1',
        'seq': 7,
        'createdAt': 2000,
      },
    });
    await _waitFor(() => events.isNotEmpty);
    expect(events.single, isA<RepeatedAck>());

    await sub.cancel();
    transport.dispose();
    harness.dispose();
  });

  test('msg.new 转为 IncomingMessage 并带发送者信息，忽略其他会话', () async {
    final harness = _Harness();
    await harness.connect();
    final transport = WsChatTransport(
      client: harness.client,
      convId: 'conv_group',
      currentUserId: 'usr_me',
      resolveSender: (senderId) => senderId == 'usr_other'
          ? const ChatSenderProfile(nickname: '小明', avatar: 'a.png')
          : null,
    );
    final events = <ChatEvent>[];
    final sub = transport.events.listen(events.add);

    harness.socketRef.push(<String, dynamic>{
      't': 'msg.new',
      'd': <String, dynamic>{
        'message': <String, dynamic>{
          'id': 'msg_9',
          'convId': 'conv_group',
          'senderId': 'usr_other',
          'seq': 9,
          'type': 'text',
          'content': '大家好',
          'clientMsgId': 'c_other',
          'createdAt': 3000,
        },
      },
    });
    harness.socketRef.push(<String, dynamic>{
      't': 'msg.new',
      'd': <String, dynamic>{
        'message': <String, dynamic>{
          'id': 'msg_10',
          'convId': 'conv_other',
          'senderId': 'usr_other',
          'seq': 10,
          'type': 'text',
          'content': '别的会话',
          'createdAt': 3001,
        },
      },
    });
    await _waitFor(() => events.length >= 1);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(events, hasLength(1));
    final incoming = events.single as IncomingMessage;
    final message = incoming.message;
    expect(message.id, 'msg_9');
    expect(message.content, '大家好');
    expect(message.isMine, isFalse);
    expect(message.status, MessageStatus.sent);
    expect(message.senderNickname, '小明');
    expect(message.senderAvatar, 'a.png');
    expect(message.seq, 9);
    expect(transport.lastSeq, 9);

    await sub.cancel();
    transport.dispose();
    harness.dispose();
  });

  test('err 携带 refId 时使对应发送失败；未连接时发送直接抛错', () async {
    final harness = _Harness();
    await harness.connect();
    final transport = WsChatTransport(
      client: harness.client,
      convId: 'conv_1',
      currentUserId: 'usr_me',
    );

    final future = transport.send('conv_1', _mine('c2'));
    await _waitFor(() => harness.socketRef.sent.length >= 2);
    final sent = jsonDecode(harness.socketRef.sent.last) as Map<String, dynamic>;
    harness.socketRef.push(<String, dynamic>{
      't': 'err',
      'd': <String, dynamic>{
        'code': 'FORBIDDEN',
        'message': '对方已不是你的好友',
        'refId': sent['id'],
      },
    });
    await expectLater(future, throwsA(isA<StateError>()));

    harness.client.disconnect();
    await expectLater(
      transport.send('conv_1', _mine('c3')),
      throwsA(isA<StateError>()),
    );

    transport.dispose();
    harness.dispose();
  });

  test('断线后重连成功触发 reconnects，补拉完成后不会无限循环', () async {
    final harness = _Harness();
    await harness.connect();
    final transport = WsChatTransport(
      client: harness.client,
      convId: 'conv_1',
      currentUserId: 'usr_me',
    );
    var reconnectCount = 0;
    final sub = transport.reconnects.listen((_) => reconnectCount++);
    await Future<void>.delayed(Duration.zero);
    expect(reconnectCount, 0);

    await harness.socketRef.serverClose(1006);
    await _waitFor(
      () =>
          harness.sockets.length >= 2 &&
          harness.sockets.last.sent.any((raw) => raw.contains('"t":"auth"')),
    );
    harness.sockets.last.push(<String, dynamic>{
      't': 'auth.ok',
      'd': <String, dynamic>{'userId': 'usr_me', 'serverTime': 2},
    });
    await _waitFor(() => reconnectCount == 1);

    await sub.cancel();
    transport.dispose();
    harness.dispose();
  });

  test('ChatHistorySync 按 afterSeq 分页补拉直至返回不足一页', () async {
    final repository = _PagedConversationRepository([
      [
        const Message(
          id: 'm1',
          convId: 'conv_1',
          senderId: 'u1',
          seq: 1,
          type: 'text',
          content: 'a',
          createdAt: 1,
        ),
        const Message(
          id: 'm2',
          convId: 'conv_1',
          senderId: 'u1',
          seq: 2,
          type: 'text',
          content: 'b',
          createdAt: 2,
        ),
      ],
      [
        const Message(
          id: 'm3',
          convId: 'conv_1',
          senderId: 'u1',
          seq: 3,
          type: 'text',
          content: 'c',
          createdAt: 3,
        ),
      ],
    ]);
    final sync = ChatHistorySync(
      repository: repository,
      convId: 'conv_1',
      pageSize: 2,
    );
    final result = await sync.pullAfter(0);
    expect(result.map((m) => m.seq), [1, 2, 3]);
    expect(repository.afterSeqs, [0, 2]);
  });
}
