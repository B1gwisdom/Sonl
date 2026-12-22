import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sonl/features/chat/chat_controller.dart';
import 'package:sonl/features/chat/chat_message.dart';
import 'package:sonl/features/chat/chat_page.dart';
import 'package:sonl/features/chat/mock_chat_transport.dart';
import 'package:sonl/features/chat/mock_connection_controller.dart';

void main() {
  testWidgets('模拟断线经过连接中后恢复', (tester) async {
    final connection = MockConnectionController();
    final states = <MockConnectionStatus>[];
    connection.addListener(() => states.add(connection.status));
    connection.simulateDisconnect();
    expect(connection.status, MockConnectionStatus.disconnected);
    await tester.pump(const Duration(seconds: 2));
    expect(connection.status, MockConnectionStatus.connecting);
    await tester.pump(const Duration(seconds: 1));
    expect(connection.status, MockConnectionStatus.connected);
    expect(states, [
      MockConnectionStatus.disconnected,
      MockConnectionStatus.connecting,
      MockConnectionStatus.connected,
    ]);
    connection.dispose();
  });

  testWidgets('主动恢复和释放会取消待执行的恢复', (tester) async {
    final connection = MockConnectionController();
    var notifications = 0;
    connection.addListener(() => notifications++);
    connection.simulateDisconnect();
    connection.restore();
    await tester.pump(const Duration(seconds: 5));
    expect(connection.status, MockConnectionStatus.connected);
    expect(notifications, 2);
    connection.simulateDisconnect();
    connection.dispose();
    await tester.pump(const Duration(seconds: 5));
    expect(connection.status, MockConnectionStatus.disconnected);
    expect(notifications, 3);
  });

  testWidgets('离线发送失败，恢复后重试保留 ID', (tester) async {
    final transport = MockChatTransport(
      delay: const Duration(milliseconds: 100),
    );
    final controller = ChatController(convId: 'demo', transport: transport);
    transport.connection.simulateDisconnect();
    controller.send('离线消息');
    final id = controller.messages.single.id;
    await tester.pump();
    expect(controller.messages.single.status, MessageStatus.failed);
    transport.connection.restore();
    controller.retry(id);
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.messages.single.id, id);
    expect(controller.messages.single.status, MessageStatus.sent);
    controller.dispose();
  });

  testWidgets('页面显示模拟状态，退出释放连接和待发送任务', (tester) async {
    final transport = MockChatTransport(delay: const Duration(seconds: 10));
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(convId: 'demo', createTransport: () => transport),
      ),
    );
    transport.connection.simulateDisconnect();
    await tester.pump();
    expect(find.text('连接已断开，正在重连（模拟）'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('正在连接（模拟）'), findsOneWidget);
    transport.connection.restore();
    await tester.pump();
    expect(find.text('正在连接（模拟）'), findsNothing);

    await tester.enterText(find.byType(TextField), '退出前发送');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pump();
    expect(find.text('发送中…'), findsOneWidget);
    transport.connection.simulateDisconnect();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 15));
    expect(transport.connection.status, MockConnectionStatus.disconnected);
    expect(tester.takeException(), isNull);
  });
}
