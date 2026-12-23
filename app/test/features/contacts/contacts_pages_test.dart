import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/core/providers.dart';
import 'package:sonl/core/theme/app_theme.dart';
import 'package:sonl/data/models/friend_request.dart';
import 'package:sonl/data/models/user.dart';
import 'package:sonl/features/contacts/add_friend_page.dart';
import 'package:sonl/features/contacts/contacts_page.dart';
import 'package:sonl/features/contacts/friend_requests_page.dart';

import '../../support/fakes.dart';

void main() {
  testWidgets('联系人页展示好友与在线状态', (tester) async {
    final friends = FakeFriendRepository()
      ..friends = const [
        User(
          id: 'usr_2',
          username: 'demo2',
          nickname: '云朵二号',
          online: true,
          createdAt: 1,
        ),
        User(
          id: 'usr_3',
          username: 'demo3',
          nickname: '云朵三号',
          online: false,
          createdAt: 1,
        ),
      ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [friendRepositoryProvider.overrideWithValue(friends)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: ContactsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('云朵二号'), findsOneWidget);
    expect(find.textContaining('在线'), findsOneWidget);
    expect(find.textContaining('离线'), findsOneWidget);
    expect(find.text('添加好友'), findsOneWidget);
    expect(find.text('好友申请'), findsOneWidget);
  });

  testWidgets('添加好友页搜索并发送申请', (tester) async {
    final users = FakeUserRepository()
      ..searchResults = const [
        UserSearchItem(
          user: User(
            id: 'usr_4',
            username: 'demo4',
            nickname: '小满',
            createdAt: 1,
          ),
          isFriend: false,
        ),
      ];
    final friends = FakeFriendRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(users),
          friendRepositoryProvider.overrideWithValue(friends),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AddFriendPage(),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('friend-search-input')),
      '小满',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(Card), matching: find.text('小满')),
      findsOneWidget,
    );
    expect(users.queries, contains('小满'));

    await tester.tap(find.byKey(const ValueKey('send-request-usr_4')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('request-message')),
      '我是同学',
    );
    await tester.tap(find.byKey(const ValueKey('confirm-send-request')));
    await tester.pumpAndSettle();
    expect(friends.sent.single, ('usr_4', '我是同学'));
  });

  testWidgets('好友申请页同意后清空待处理项', (tester) async {
    final friends = FakeFriendRepository()
      ..requests = FriendRequestList(
        incoming: const [
          FriendRequest(
            id: 'fr_1',
            fromId: 'usr_2',
            toId: 'usr_me',
            status: 'pending',
            message: '我是小明',
            createdAt: 1,
            fromUser: User(
              id: 'usr_2',
              username: 'demo2',
              nickname: '小明',
              createdAt: 1,
            ),
          ),
        ],
        outgoing: const [],
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [friendRepositoryProvider.overrideWithValue(friends)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const FriendRequestsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('小明'), findsOneWidget);
    expect(find.text('“我是小明”'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('accept-fr_1')));
    await tester.pumpAndSettle();

    expect(friends.accepted, ['fr_1']);
    expect(find.text('暂无好友申请'), findsOneWidget);
  });
}
