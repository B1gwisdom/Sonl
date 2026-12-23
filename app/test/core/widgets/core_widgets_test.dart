import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/core/theme/app_theme.dart';
import 'package:sonl/core/widgets/app_text_field.dart';
import 'package:sonl/core/widgets/cloud_header.dart';
import 'package:sonl/core/widgets/empty_state.dart';
import 'package:sonl/core/widgets/loading_view.dart';
import 'package:sonl/core/widgets/primary_button.dart';
import 'package:sonl/core/widgets/section_title.dart';
import 'package:sonl/core/widgets/unread_badge.dart';
import 'package:sonl/core/widgets/user_avatar.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  testWidgets('PrimaryButton 触发点击且 loading 时禁用', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _wrap(
        PrimaryButton(label: '登录', icon: Icons.login, onPressed: () => taps++),
      ),
    );
    await tester.tap(find.text('登录'));
    expect(taps, 1);

    await tester.pumpWidget(
      _wrap(const PrimaryButton(label: '提交中', loading: true, onPressed: null)),
    );
    expect(find.text('提交中'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('AppTextField 输入与校验', (tester) async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await tester.pumpWidget(
      _wrap(
        Form(
          key: formKey,
          child: AppTextField(
            controller: controller,
            label: '用户名',
            prefixIcon: Icons.person_outline,
            validator: (value) =>
                (value ?? '').trim().isEmpty ? '请输入用户名' : null,
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), 'demo1');
    expect(controller.text, 'demo1');
    controller.clear();
    await tester.pump();
    expect(formKey.currentState?.validate(), isFalse);
    await tester.pump();
    expect(find.text('请输入用户名'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('UserAvatar 显示首字与在线状态点', (tester) async {
    await tester.pumpWidget(
      _wrap(const UserAvatar(name: '云朵一号', avatar: 'avatar_01', online: true)),
    );
    expect(find.text('云'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(UserAvatar), matching: find.byType(Stack)),
      findsOneWidget,
    );
  });

  testWidgets('AppUnreadBadge 显示与隐藏角标', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const AppUnreadBadge(
          count: 120,
          child: Icon(Icons.chat_bubble_outline),
        ),
      ),
    );
    expect(find.text('99+'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const AppUnreadBadge(count: 0, child: Icon(Icons.chat_bubble_outline)),
      ),
    );
    expect(find.text('0'), findsNothing);
  });

  testWidgets('EmptyState 与 SectionTitle 操作回调', (tester) async {
    var action = 0;
    await tester.pumpWidget(
      _wrap(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmptyState(
              icon: Icons.inbox_outlined,
              title: '暂无内容',
              description: '稍后再试',
              actionLabel: '刷新',
              onAction: () => action++,
            ),
            SectionTitle(
              title: '好友申请',
              actionLabel: '全部',
              onAction: () => action++,
            ),
          ],
        ),
      ),
    );
    expect(find.text('暂无内容'), findsOneWidget);
    await tester.tap(find.text('刷新'));
    await tester.tap(find.text('全部'));
    expect(action, 2);
  });

  testWidgets('CloudHeader 与 LoadingView/ErrorRetryView', (tester) async {
    var retry = 0;
    await tester.pumpWidget(
      _wrap(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CloudHeader(title: 'Sonl', subtitle: '在云端遇见你'),
            const LoadingView(message: '加载中…'),
            ErrorRetryView(message: '加载失败', onRetry: () => retry++),
          ],
        ),
      ),
    );
    expect(find.text('Sonl'), findsOneWidget);
    expect(find.text('在云端遇见你'), findsOneWidget);
    expect(find.text('加载中…'), findsOneWidget);
    await tester.tap(find.text('重试'));
    expect(retry, 1);
  });
}
