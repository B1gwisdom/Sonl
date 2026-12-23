import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sonl/core/providers.dart';
import 'package:sonl/core/theme/app_theme.dart';
import 'package:sonl/data/models/conversation.dart';
import 'package:sonl/data/models/message.dart';
import 'package:sonl/data/repositories/conversation_repository.dart';
import 'package:sonl/features/home/conversation_list_page.dart';

class _FakeConversationRepository implements ConversationRepository {
  _FakeConversationRepository(this.conversations);

  final List<Conversation> conversations;

  @override
  Future<List<Conversation>> listConversations() async => conversations;

  @override
  Future<List<Conversation>> listGroups() async => const [];

  @override
  Future<Conversation> createSingleConversation(String peerId) async =>
      throw UnimplementedError();

  @override
  Future<Conversation> createGroupConversation({
    required String name,
    required List<String> memberIds,
  }) async => throw UnimplementedError();

  @override
  Future<List<Message>> listMessages(
    String convId, {
    int? beforeSeq,
    int? afterSeq,
    int limit = 30,
  }) async => const [];

  @override
  Future<Conversation> addMembers(String convId, List<String> userIds) async =>
      throw UnimplementedError();

  @override
  Future<void> removeMember(String convId, String userId) async {}

  @override
  Future<void> markRead(String convId, int seq) async {}
}

Conversation _conversation({
  required String id,
  required String title,
  required int lastMsgAt,
  int unread = 0,
  String? preview,
}) {
  return Conversation(
    id: id,
    type: 'group',
    name: title,
    memberIds: const ['usr_1', 'usr_2'],
    members: const [],
    lastMessage: preview == null
        ? null
        : Message(
            id: 'msg_$id',
            convId: id,
            senderId: 'usr_2',
            seq: 1,
            type: 'text',
            content: preview,
            createdAt: lastMsgAt,
          ),
    lastSeq: 1,
    unread: unread,
    lastMsgAt: lastMsgAt,
    createdAt: 100,
  );
}

void main() {
  testWidgets('会话列表按最后消息时间倒序并展示未读角标与预览', (tester) async {
    final repo = _FakeConversationRepository([
      _conversation(id: 'old', title: '旧会话', lastMsgAt: 100, preview: '旧消息'),
      _conversation(
        id: 'new',
        title: '新会话',
        lastMsgAt: 300,
        unread: 3,
        preview: '最新消息',
      ),
      _conversation(id: 'mid', title: '中间会话', lastMsgAt: 200),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: ConversationListPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final newTop = tester.getTopLeft(find.text('新会话')).dy;
    final midTop = tester.getTopLeft(find.text('中间会话')).dy;
    final oldTop = tester.getTopLeft(find.text('旧会话')).dy;
    expect(newTop, lessThan(midTop));
    expect(midTop, lessThan(oldTop));
    expect(find.text('3'), findsOneWidget);
    expect(find.text('最新消息'), findsOneWidget);
    expect(find.text('暂无消息'), findsOneWidget);
  });

  testWidgets('点击会话跳转 /chat/:convId 并携带名称', (tester) async {
    final repo = _FakeConversationRepository([
      _conversation(id: 'conv_1', title: '周末小分队', lastMsgAt: 500),
    ]);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: ConversationListPage()),
        ),
        GoRoute(
          path: '/chat/:convId',
          builder: (context, state) => Scaffold(
            body: Text(
              '${state.pathParameters['convId']}|${state.uri.queryParameters['name']}',
            ),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('周末小分队'));
    await tester.pumpAndSettle();
    expect(find.text('conv_1|周末小分队'), findsOneWidget);
  });
}
