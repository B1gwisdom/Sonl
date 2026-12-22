import 'package:flutter/material.dart';

import '../mock_connection_controller.dart';

/// 在模拟断线期间提示状态，恢复后隐藏。
class MockConnectionBanner extends StatelessWidget {
  const MockConnectionBanner({super.key, required this.status});

  final MockConnectionStatus status;

  @override
  Widget build(BuildContext context) {
    if (status == MockConnectionStatus.connected) {
      return const SizedBox.shrink();
    }
    final colors = Theme.of(context).colorScheme;
    final text = status == MockConnectionStatus.connecting
        ? '正在连接（模拟）'
        : '连接已断开，正在重连（模拟）';
    return Container(
      width: double.infinity,
      color: colors.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(text, style: TextStyle(color: colors.onErrorContainer)),
    );
  }
}
