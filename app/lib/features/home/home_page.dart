import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/env.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/decorations.dart';
import '../auth/auth_controller.dart';

/// 占位首页：B0 用于验证工程可运行与环境注入，B5 由真实会话列表替换；
/// B1 起作为主题令牌的示例页（浅粉背景 + 白卡片 + 24dp 圆角 + 云朵色）。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = context.tokens;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sonl'),
        actions: [
          IconButton(
            tooltip: '退出登录',
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: tokens.pagePadding,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.xl),
            decoration: BoxDecoration(
              color: tokens.card,
              borderRadius: BorderRadius.circular(tokens.cardRadius),
              boxShadow: tokens.cardShadow,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_rounded, size: 72, color: AppColors.primary),
                const SizedBox(height: AppSpacing.md),
                Text('Sonl', style: theme.textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.sm),
                Text('客户端骨架已就绪', style: theme.textTheme.bodyMedium),
                const SizedBox(height: AppSpacing.xl),
                Text('API_BASE: ${Env.apiBase}', style: theme.textTheme.bodySmall),
                Text('WS_BASE: ${Env.wsBase}', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
