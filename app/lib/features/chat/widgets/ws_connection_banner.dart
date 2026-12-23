import 'package:flutter/material.dart';

import '../../../core/ws/ws_client.dart';

/// 真实 WS 连接异常时的顶部提示条，已连接时隐藏。
class WsConnectionBanner extends StatelessWidget {
  const WsConnectionBanner({super.key, required this.state});

  final WsClientState state;

  @override
  Widget build(BuildContext context) {
    if (state.isConnected) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final text = switch (state.status) {
      WsConnectionStatus.connecting => '正在连接服务器…',
      WsConnectionStatus.reconnecting =>
        '连接已断开，正在重连（第 ${state.attempt} 次）…',
      WsConnectionStatus.unauthorized => '连接认证失败，请重新登录',
      WsConnectionStatus.disconnected => '连接已断开',
      WsConnectionStatus.connected => '',
    };
    return Container(
      width: double.infinity,
      color: colors.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(text, style: TextStyle(color: colors.onErrorContainer)),
    );
  }
}
