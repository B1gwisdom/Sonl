import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sonl/core/providers.dart';
import 'package:sonl/core/theme/app_theme.dart';
import 'package:sonl/data/models/conversation.dart';
import 'package:sonl/data/models/user.dart';
import 'package:sonl/features/groups/create_group_page.dart';
import 'package:sonl/features/groups/groups_page.dart';

import '../../support/fakes.dart';

void main() {
  testWidgets('群列表展示群名与成员数', (tester) async {
    final conversations = FakeConversationRepository()
      ..groups = const [
        Conversation(
          id: 'conv_group_1',
          type: 'group',
          name: '周末小分队',
          memberIds: ['usr_1', 'usr_2', 'usr_3'],
          members: [
            User(id: 'usr_1', username: 'demo1', nickname: '云朵一号', createdAt: 1),
            User(id: 'usr_2', username: 'demo2', nickname: '云朵二号', createdAt: 1),
            User(id: 'usr_3', username: 'demo3', nickname: '云朵三号', createdAt: 1),
          ],
          lastSeq: 3,
          unread: 0,
          lastMsgAt: 10,
          createdAt: 1,
        ),
      ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(conversations),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: GroupsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('周末小分队'), findsOneWidget);
    expect(find.text('成员 3 人'), findsOneWidget);
    expect(find.byKey(const ValueKey('groups-create')), findsOneWidget);
  });

  testWidgets('创建群聊勾选好友并提交', (tester) async {
    final friends = FakeFriendRepository()
      ..friends = const [
        User(
          id: 'usr_2',
          username: 'demo2',
          nickname: '云朵二号',
          createdAt: 1,
        ),
      ];
    final conversations = FakeConversationRepository();
    final router = GoRouter(
      initialLocation: '/groups/create',
      routes: [
        GoRoute(
          path: '/groups/create',
          builder: (_, _) => const CreateGroupPage(),
        ),
        GoRoute(
          path: '/chat/:convId',
          builder: (context, state) => Scaffold(
            body: Text('${state.pathParameters['convId']}|${state.uri.queryParameters['name']}'),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          friendRepositoryProvider.overrideWithValue(friends),
          conversationRepositoryProvider.overrideWithValue(conversations),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('group-name')), '学习小组');
    await tester.tap(find.byKey(const ValueKey('group-friend-usr_2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('group-create-submit')));
    await tester.pumpAndSettle();

    expect(conversations.createdGroups.single.name, '学习小组');
    expect(conversations.createdGroups.single.memberIds, ['usr_2']);
    expect(find.text('conv_group_new|学习小组'), findsOneWidget);
  });
}
