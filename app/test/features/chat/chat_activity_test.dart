import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/core/ws/presence_handler.dart';
import 'package:sonl/features/chat/chat_activity.dart';
import 'package:sonl/features/chat/chat_page.dart';

void main() {
  testWidgets('输入状态按会话隔离，连续事件刷新三秒计时', (tester) async {
    final activity = ChatActivity(transport: MockActivityTransport());
    void typing(String conv) => activity.handleFrame('typing', {
      'convId': conv,
      'userId': 'u1',
      'nickname': '小明',
      'typing': true,
    });
    typing('a');
    expect(activity.typing.users('a'), ['u1']);
    expect(activity.typing.users('b'), isEmpty);
    await tester.pump(const Duration(seconds: 2));
    typing('a');
    await tester.pump(const Duration(seconds: 2));
    expect(activity.typing.users('a'), ['u1']);
    await tester.pump(const Duration(seconds: 1));
    expect(activity.typing.users('a'), isEmpty);
    typing('b');
    activity.dispose();
    await tester.pump(const Duration(seconds: 4));
  });

  test('在线状态与已读进度更新，忽略重复和倒退', () async {
    final transport = MockActivityTransport();
    final activity = ChatActivity(transport: transport);
    expect(activity.presence.status('u'), PresenceStatus.unknown);
    activity.handleFrame('presence', {'userId': 'u', 'online': true});
    expect(activity.presence.status('u'), PresenceStatus.online);
    activity.handleFrame('presence', {'userId': 'u', 'online': false});
    expect(activity.presence.status('u'), PresenceStatus.offline);
    for (final seq in [8, 8, 3]) {
      activity.handleFrame('msg.read', {
        'convId': 'a',
        'userId': 'u',
        'seq': seq,
      });
      await activity.reportRead('a', seq);
    }
    expect(activity.reads.readSeq('a', 'u'), 8);
    expect(activity.reads.readSeq('b', 'u'), 0);
    expect(transport.readCalls, [('a', 8)]);
    activity.handleFrame('typing', {'convId': 42});
    activity.dispose();
  });

  testWidgets('聊天显示输入、在线和已读，并在退出时释放监听', (tester) async {
    final activity = ChatActivity(transport: MockActivityTransport());
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          key: const ValueKey('a'),
          convId: 'a',
          activity: activity,
        ),
      ),
    );
    activity.handleFrame('typing', {
      'convId': 'a',
      'userId': 'peer',
      'nickname': '小明',
      'typing': true,
    });
    activity.handleFrame('presence', {'userId': 'peer', 'online': true});
    activity.handleFrame('msg.read', {
      'convId': 'a',
      'userId': 'peer',
      'seq': 6,
    });
    await tester.pump();
    expect(find.text('小明 正在输入…'), findsOneWidget);
    expect(find.text('在线'), findsOneWidget);
    expect(find.text('已读'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    activity.dispose();
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('输入状态节流并在清空时结束', (tester) async {
    final transport = MockActivityTransport();
    final activity = ChatActivity(transport: transport);
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(convId: 'a', activity: activity),
      ),
    );
    await tester.enterText(find.byType(TextField), '你');
    await tester.enterText(find.byType(TextField), '你好');
    expect(transport.typingCalls, [('a', true)]);
    await tester.enterText(find.byType(TextField), '');
    expect(transport.typingCalls.last, ('a', false));
    await tester.pumpWidget(const SizedBox());
    activity.dispose();
  });

  testWidgets('切换会话不显示旧提示，并结束旧会话的输入状态', (tester) async {
    final transport = MockActivityTransport();
    final activity = ChatActivity(transport: transport);
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(convId: 'a', activity: activity),
      ),
    );
    activity.handleFrame('typing', {
      'convId': 'a',
      'userId': 'u',
      'nickname': '小明',
      'typing': true,
    });
    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump();
    expect(find.text('小明 正在输入…'), findsOneWidget);
    expect(transport.readCalls.any((call) => call.$1 == 'a'), isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          key: const ValueKey('b'),
          convId: 'b',
          activity: activity,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('小明 正在输入…'), findsNothing);
    expect(activity.typing.users('a'), isEmpty);
    expect(transport.typingCalls.last, ('a', false));
    await tester.pumpWidget(const SizedBox());
    activity.dispose();
  });
}
