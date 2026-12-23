import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/features/chat/chat_message.dart';
import 'package:sonl/features/chat/chat_page.dart';
import 'package:sonl/features/chat/mock_chat_transport.dart';

void main() {
  testWidgets('连续发送、失败重试保留原气泡', (tester) async {
    final transport = MockChatTransport(
      delay: const Duration(milliseconds: 100),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          convId: 'a',
          initialMessages: const [],
          enableSendAnimation: false,
          createTransport: () => transport,
        ),
      ),
    );
    final input = find.byType(TextField);
    final send = find.byKey(const ValueKey('send-message'));
    transport.failNextSend();
    await tester.enterText(input, '第一条');
    await tester.pump();
    await tester.tap(send);
    await tester.pump();
    expect(find.text('发送中…'), findsOneWidget);
    await tester.enterText(input, '第二条');
    await tester.pump();
    await tester.tap(send);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('发送失败 · 重试'), findsOneWidget);
    await tester.tap(find.text('发送失败 · 重试'));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('第一条'), findsOneWidget);
    expect(find.text('第二条'), findsOneWidget);
    expect(find.text('发送失败 · 重试'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('快速切换会话忽略旧发送结果', (tester) async {
    final transport = MockChatTransport(delay: const Duration(seconds: 1));
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          key: const ValueKey('a'),
          convId: 'a',
          initialMessages: const [],
          enableSendAnimation: false,
          createTransport: () => transport,
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '旧会话');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pump();
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          key: const ValueKey('b'),
          convId: 'b',
          initialMessages: [
            ChatMessage(
              id: 'b1',
              content: '新会话',
              createdAt: DateTime(2026),
              isMine: false,
            ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('旧会话'), findsNothing);
    expect(find.text('新会话'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
