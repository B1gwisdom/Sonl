import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/features/chat/chat_controller.dart';
import 'package:sonl/features/chat/chat_history_page.dart';
import 'package:sonl/features/chat/chat_message.dart';
import 'package:sonl/features/chat/chat_page.dart';
import 'package:sonl/features/chat/mock_chat_transport.dart';
import 'package:sonl/features/chat/widgets/message_bubble.dart';

ChatMessage message(int seq) => ChatMessage(
  id: 'm$seq',
  content: '消息 $seq',
  createdAt: DateTime(2026, 1, 1).add(Duration(minutes: seq)),
  isMine: seq.isEven,
  seq: seq,
);

void main() {
  test('历史合并去重并保持顺序', () {
    final controller = ChatController(
      convId: 'a',
      transport: MockChatTransport(),
      initialMessages: [message(3), message(4)],
    );
    expect(controller.prependHistory([message(2), message(1), message(3)]), 2);
    expect(controller.messages.map((m) => m.seq), [1, 2, 3, 4]);
    expect(controller.prependHistory([message(1)]), 0);
    controller.dispose();
  });

  testWidgets('千条消息按需构建，长文本可换行', (tester) async {
    final messages = List.generate(1000, (i) => message(i + 1));
    messages[999] = ChatMessage(
      id: 'long',
      content: '长消息内容' * 200,
      createdAt: DateTime(2026),
      isMine: false,
      seq: 1000,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(convId: 'a', initialMessages: messages),
      ),
    );
    await tester.pump();
    expect(find.byType(ListView), findsOneWidget);
    expect(find.byType(MessageBubble).evaluate().length, lessThan(100));
    expect(find.text('消息 1'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('加载历史失败可重试，历史不会滚回底部', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          convId: 'a',
          initialMessages: List.generate(20, (i) => message(i + 31)),
          loadOlder: (cursor) async {
            calls++;
            if (calls == 1) throw StateError('offline');
            expect(cursor, 31);
            return ChatHistoryPage(
              messages: List.generate(30, (i) => message(i + 1)),
              hasMore: false,
            );
          },
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 12 && calls == 0; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, 500));
      await tester.pumpAndSettle();
    }
    expect(calls, 1);
    final retry = find.text('历史消息加载失败 · 重试');
    await tester.ensureVisible(retry);
    final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
    final before = scroll.offset;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(scroll.offset, closeTo(before, 2));
    expect(find.byTooltip('回到最新消息'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('退出页面后忽略尚未完成的历史请求', (tester) async {
    final pending = Completer<ChatHistoryPage>();
    var started = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          convId: 'a',
          initialMessages: List.generate(20, (i) => message(i + 31)),
          loadOlder: (_) {
            started = true;
            return pending.future;
          },
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 12 && !started; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, 500));
      await tester.pump();
    }
    expect(started, isTrue);
    await tester.pumpWidget(const SizedBox());
    pending.complete(const ChatHistoryPage(messages: [], hasMore: false));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
