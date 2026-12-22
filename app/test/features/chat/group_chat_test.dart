import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/features/chat/chat_page.dart';
import 'package:sonl/features/chat/group_repository.dart';
import 'package:sonl/features/chat/widgets/group_message_bubble.dart';

void main() {
  test('模拟邀请会忽略已在群内及重复的成员', () async {
    final demo = createDemoGroup();
    final updated = await demo.repository.invite(demo.group.id, [
      'peer-1',
      'peer-3',
      'peer-3',
    ]);
    expect(updated.members, hasLength(4));
    expect(updated.members.where((m) => m.id == 'peer-3'), hasLength(1));
  });

  testWidgets('群聊展示不同发送者，单聊仍可打开', (tester) async {
    final demo = createDemoGroup();
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          convId: demo.group.id,
          group: demo.group,
          groupRepository: demo.repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GroupMessageBubble), findsWidgets);
    expect(find.text('云朵二号'), findsWidgets);
    expect(find.text('小满'), findsWidgets);
    expect(find.byTooltip('群详情'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      const MaterialApp(home: ChatPage(convId: 'single')),
    );
    await tester.pumpAndSettle();
    expect(find.text('云朵二号'), findsOneWidget);
    expect(find.byType(GroupMessageBubble), findsNothing);
    expect(find.byTooltip('群详情'), findsNothing);
  });

  testWidgets('邀请后更新人数并排除已有成员，取消退群保持详情', (tester) async {
    final demo = createDemoGroup();
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          convId: demo.group.id,
          group: demo.group,
          groupRepository: demo.repository,
        ),
      ),
    );
    await tester.tap(find.byTooltip('群详情'));
    await tester.pumpAndSettle();
    expect(find.text('成员 3 人'), findsOneWidget);
    await tester.tap(find.text('邀请成员'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('云朵二号'),
      ),
      findsNothing,
    );
    await tester.tap(find.text('桃桃'));
    await tester.pump();
    await tester.tap(find.text('确认邀请'));
    await tester.pumpAndSettle();
    expect(find.text('成员 4 人'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('桃桃')),
      findsNothing,
    );
    await tester.tap(find.text('邀请成员'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('桃桃')),
      findsNothing,
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('退出群聊'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('退出群聊'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('成员 4 人'), findsOneWidget);
  });

  testWidgets('确认退群通知上层并返回', (tester) async {
    final demo = createDemoGroup();
    String? left;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<String>(
                MaterialPageRoute(
                  builder: (_) => ChatPage(
                    convId: demo.group.id,
                    group: demo.group,
                    groupRepository: demo.repository,
                    onLeftGroup: (id) => left = id,
                  ),
                ),
              ),
              child: const Text('会话列表'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('会话列表'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('群详情'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('退出群聊'));
    await tester.tap(find.text('退出群聊'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认退出'));
    await tester.pumpAndSettle();
    expect(left, demo.group.id);
    expect(find.text('会话列表'), findsOneWidget);
  });
}
