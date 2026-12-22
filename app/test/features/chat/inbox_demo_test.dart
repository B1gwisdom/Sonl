import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/features/chat/inbox_demo_page.dart';

void main() {
  testWidgets('演示列表、横幅跳转和当前聊天接收', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: InboxDemoPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('模拟小明发消息'));
    await tester.pump();
    expect(find.text('未读总数 1'), findsOneWidget);
    await tester.tap(find.text('你好，这是第 1 条模拟消息。'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.byTooltip('模拟消息操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('模拟收到对方消息'));
    await tester.pumpAndSettle();
    expect(find.text('你好，这是第 2 条模拟消息。'), findsOneWidget);
    await tester.tap(find.byTooltip('模拟消息操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('模拟学习群收到 3 条'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('未读总数 3'), findsOneWidget);
  });
}
