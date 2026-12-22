import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/core/notifications/in_app_banner.dart';
import 'package:sonl/core/notifications/local_notifier.dart';
import 'package:sonl/features/chat/chat_message.dart';
import 'package:sonl/features/chat/notifiers/chat_inbox.dart';
import 'package:sonl/features/chat/notifiers/message_notice.dart';
import 'package:sonl/features/chat/notifiers/unread_notifier.dart';
import 'package:sonl/features/chat/widgets/unread_badge.dart';

MessageNotice notice(String id, {String conv = 'a', bool mine = false}) =>
    MessageNotice(
      convId: conv,
      conversationName: conv,
      senderName: '小明',
      message: ChatMessage(
        id: id,
        content: '你好',
        createdAt: DateTime(2026),
        isMine: mine,
      ),
    );

void main() {
  test('未读按会话计数并去重、清零', () {
    final unread = UnreadNotifier();
    unread.setViewing('a');
    unread.record(notice('1'));
    unread.record(notice('2', conv: 'b', mine: true));
    unread.record(notice('3', conv: 'b'));
    unread.record(notice('3', conv: 'b'));
    unread.record(notice('4', conv: 'c'));
    expect(unread.count('a'), 0);
    expect(unread.count('b'), 1);
    expect(unread.count('c'), 1);
    expect(unread.total, 2);
    unread.setViewing('b');
    expect(unread.count('b'), 0);
    expect(unread.total, 1);
    unread.setViewing(null);
    unread.record(notice('1'));
    expect(unread.count('a'), 0);
    unread.dispose();
  });

  testWidgets('角标隐藏、显示数字和 99+', (tester) async {
    Future<void> render(int count) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UnreadBadge(count: count, child: const Text('会话')),
        ),
      ),
    );
    await render(0);
    expect(find.text('0'), findsNothing);
    await render(12);
    expect(find.text('12'), findsOneWidget);
    await render(100);
    expect(find.text('99+'), findsOneWidget);
  });

  testWidgets('横幅替换旧消息，点击打开对应会话并自动消失', (tester) async {
    final inbox = ChatInbox(
      localNotifier: LocalNotifier(const UnavailableNotificationBackend()),
    );
    String? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: InboxBannerHost(
          inbox: inbox,
          onOpenConversation: (id) => opened = id,
          child: const Scaffold(body: Text('列表')),
        ),
      ),
    );
    inbox.receive(notice('1'));
    inbox.receive(notice('2', conv: 'b'));
    await tester.pump();
    expect(find.byType(InAppBanner), findsOneWidget);
    await tester.tap(find.byType(InAppBanner));
    await tester.pump();
    expect(opened, 'b');
    expect(find.byType(InAppBanner), findsNothing);
    inbox.receive(notice('3'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(find.byType(InAppBanner), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    inbox.dispose();
  });

  test('后台通知可点击，拒绝或不可用时仍增加未读', () async {
    final backend = MockLocalNotificationBackend();
    final local = LocalNotifier(backend);
    String? opened;
    await local.initialize((id) => opened = id);
    expect(await local.requestPermission(), isTrue);
    final inbox = ChatInbox(localNotifier: local);
    inbox.setViewing('a');
    inbox.setForeground(false);
    inbox.receive(notice('1'));
    expect(inbox.unread.count('a'), 1);
    expect(backend.lastNotification?.convId, 'a');
    backend.tapLast();
    expect(opened, 'a');
    inbox.dispose();

    final unavailable = LocalNotifier(const UnavailableNotificationBackend());
    await unavailable.initialize((_) {});
    expect(await unavailable.requestPermission(), isFalse);
    final fallback = ChatInbox(localNotifier: unavailable)
      ..setForeground(false);
    fallback.receive(notice('2', conv: 'group'));
    expect(fallback.unread.count('group'), 1);
    expect(await unavailable.show(notice('3')), isFalse);
    fallback.dispose();
  });

  test('当前会话不弹横幅，后台恢复后清零', () {
    final inbox = ChatInbox(
      localNotifier: LocalNotifier(const UnavailableNotificationBackend()),
    );
    inbox.setViewing('a');
    inbox.receive(notice('1'));
    expect(inbox.banner, isNull);
    expect(inbox.unread.total, 0);
    inbox.setForeground(false);
    inbox.receive(notice('2'));
    expect(inbox.unread.count('a'), 1);
    inbox.setForeground(true);
    expect(inbox.unread.count('a'), 0);
    inbox.dispose();
  });
}
