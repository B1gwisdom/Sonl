import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/core/notifications/local_notifier.dart';
import 'package:sonl/core/ws/ws_client.dart';
import 'package:sonl/core/ws/ws_socket.dart';
import 'package:sonl/data/models/conversation.dart';
import 'package:sonl/data/models/message.dart';
import 'package:sonl/data/models/user.dart';
import 'package:sonl/data/repositories/conversation_repository.dart';
import 'package:sonl/features/chat/notifiers/chat_inbox.dart';
import 'package:sonl/features/chat/notifiers/message_notice.dart';
import 'package:sonl/features/chat/notifiers/ws_inbox_bridge.dart';

class _FakeWsSocket implements WsSocket {
  final _ready = Completer<void>()..complete();
  final _incoming = StreamController<dynamic>();

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  Future<void> get ready => _ready.future;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  void send(String data) {}

  @override
  Future<void> close([int? code, String? reason]) async {
    if (!_incoming.isClosed) await _incoming.close();
  }

  void push(Map<String, dynamic> frame) {
    if (!_incoming.isClosed) _incoming.add(jsonEncode(frame));
  }
}

Future<void> _waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('等待条件超时');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _ConversationRepo implements ConversationRepository {
  List<Conversation> conversations = [
    const Conversation(
      id: 'conv_group',
      type: 'group',
      name: '学习群',
      memberIds: ['usr_me', 'usr_other'],
      members: [
        User(id: 'usr_me', username: 'me', nickname: '我', createdAt: 1),
        User(
          id: 'usr_other',
          username: 'other',
          nickname: '小明',
          avatar: 'https://example.com/a.png',
          createdAt: 1,
        ),
      ],
      lastSeq: 0,
      unread: 0,
      lastMsgAt: 1,
      createdAt: 1,
    ),
  ];

  @override
  Future<List<Conversation>> listConversations() async => conversations;

  @override
  Future<List<Conversation>> listGroups() async => conversations;

  @override
  Future<Conversation> createSingleConversation(String peerId) =>
      throw UnimplementedError();

  @override
  Future<Conversation> createGroupConversation({
    required String name,
    required List<String> memberIds,
  }) => throw UnimplementedError();

  @override
  Future<List<Message>> listMessages(
    String convId, {
    int? beforeSeq,
    int? afterSeq,
    int limit = 30,
  }) async => const [];

  @override
  Future<Conversation> addMembers(String convId, List<String> userIds) =>
      throw UnimplementedError();

  @override
  Future<void> removeMember(String convId, String userId) async {}

  @override
  Future<void> markRead(String convId, int seq) async {}
}

Map<String, dynamic> _newMessageFrame({
  String id = 'msg_1',
  String convId = 'conv_group',
  String senderId = 'usr_other',
  String content = '大家好',
}) {
  return <String, dynamic>{
    't': 'msg.new',
    'd': <String, dynamic>{
      'message': <String, dynamic>{
        'id': id,
        'convId': convId,
        'senderId': senderId,
        'seq': 1,
        'type': 'text',
        'content': content,
        'createdAt': 1000,
      },
    },
  };
}

void main() {
  test('msg.new 进入收件箱：群名/发送者解析、未读累加与非当前会话横幅', () async {
    late _FakeWsSocket socket;
    final client = WsClient(
      wsUrl: 'ws://localhost:8080/ws',
      tokenProvider: () async => 'jwt',
      connector: (_) {
        socket = _FakeWsSocket();
        return socket;
      },
      heartbeatInterval: Duration.zero,
    );
    final backend = MockLocalNotificationBackend();
    final inbox = ChatInbox(localNotifier: LocalNotifier(backend));
    final repo = _ConversationRepo();
    final bridge = WsInboxBridge(
      client: client,
      inbox: inbox,
      conversations: repo,
      currentUserId: () => 'usr_me',
    );
    final events = <MessageNotice>[];
    final sub = inbox.events.listen(events.add);

    await client.connect();
    socket.push(<String, dynamic>{
      't': 'auth.ok',
      'd': <String, dynamic>{'userId': 'usr_me', 'serverTime': 1},
    });
    await _waitFor(() => client.state.isConnected);
    await bridge.refreshConversations();

    socket.push(_newMessageFrame());
    await _waitFor(() => inbox.unread.count('conv_group') == 1);
    expect(events, hasLength(1));
    final notice = events.single;
    expect(notice.conversationName, '学习群');
    expect(notice.senderName, '小明');
    expect(notice.isGroup, isTrue);
    expect(notice.message.senderNickname, '小明');
    expect(notice.message.senderAvatar, 'https://example.com/a.png');
    expect(inbox.banner?.convId, 'conv_group');
    expect(inbox.banner?.title, '学习群');

    // 当前会话查看期间不累加未读，也不弹横幅。
    inbox.dismissBanner();
    inbox.setViewing('conv_group');
    socket.push(_newMessageFrame(id: 'msg_2', content: '第二条'));
    await _waitFor(() => events.length == 2);
    expect(inbox.unread.count('conv_group'), 0);
    expect(inbox.banner, isNull);

    // 自己的消息不进入收件箱。
    socket.push(
      _newMessageFrame(id: 'msg_3', senderId: 'usr_me', content: '我发的'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(events, hasLength(2));

    await sub.cancel();
    bridge.dispose();
    inbox.dispose();
    client.dispose();
  });

  test('后台收到消息时走本地通知，授权被拒时保持未读角标', () async {
    late _FakeWsSocket socket;
    final client = WsClient(
      wsUrl: 'ws://localhost:8080/ws',
      tokenProvider: () async => 'jwt',
      connector: (_) {
        socket = _FakeWsSocket();
        return socket;
      },
      heartbeatInterval: Duration.zero,
    );
    final backend = MockLocalNotificationBackend(grantPermission: false);
    final notifier = LocalNotifier(backend);
    final inbox = ChatInbox(localNotifier: notifier);
    final repo = _ConversationRepo();
    final bridge = WsInboxBridge(
      client: client,
      inbox: inbox,
      conversations: repo,
      currentUserId: () => 'usr_me',
    );

    await client.connect();
    socket.push(<String, dynamic>{
      't': 'auth.ok',
      'd': <String, dynamic>{'userId': 'usr_me', 'serverTime': 1},
    });
    await _waitFor(() => client.state.isConnected);
    await bridge.refreshConversations();

    inbox.setForeground(false);
    final allowed = await notifier.requestPermission();
    expect(allowed, isFalse);
    socket.push(_newMessageFrame());
    await _waitFor(() => inbox.unread.count('conv_group') == 1);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(backend.lastNotification, isNull);

    bridge.dispose();
    inbox.dispose();
    client.dispose();
  });

  test('conversation.new 更新会话缓存，后续 msg.new 可解析新会话名称', () async {
    late _FakeWsSocket socket;
    final client = WsClient(
      wsUrl: 'ws://localhost:8080/ws',
      tokenProvider: () async => 'jwt',
      connector: (_) {
        socket = _FakeWsSocket();
        return socket;
      },
      heartbeatInterval: Duration.zero,
    );
    final inbox = ChatInbox(
      localNotifier: LocalNotifier(const UnavailableNotificationBackend()),
    );
    final repo = _ConversationRepo();
    final bridge = WsInboxBridge(
      client: client,
      inbox: inbox,
      conversations: repo,
      currentUserId: () => 'usr_me',
    );
    final events = <MessageNotice>[];
    final sub = inbox.events.listen(events.add);

    await client.connect();
    socket.push(<String, dynamic>{
      't': 'auth.ok',
      'd': <String, dynamic>{'userId': 'usr_me', 'serverTime': 1},
    });
    await _waitFor(() => client.state.isConnected);
    await bridge.refreshConversations();

    socket.push(<String, dynamic>{
      't': 'conversation.new',
      'd': <String, dynamic>{
        'conversation': <String, dynamic>{
          'id': 'conv_new',
          'type': 'single',
          'memberIds': ['usr_me', 'usr_peer'],
          'members': <Map<String, dynamic>>[],
          'peer': <String, dynamic>{
            'id': 'usr_peer',
            'username': 'peer',
            'nickname': '小红',
            'createdAt': 1,
          },
          'lastSeq': 0,
          'unread': 0,
          'lastMsgAt': 1,
          'createdAt': 1,
        },
      },
    });
    socket.push(_newMessageFrame(convId: 'conv_new', senderId: 'usr_peer'));
    await _waitFor(() => events.isNotEmpty);
    expect(events.single.conversationName, '小红');
    expect(events.single.senderName, '小红');
    expect(events.single.isGroup, isFalse);

    await sub.cancel();
    bridge.dispose();
    inbox.dispose();
    client.dispose();
  });
}
