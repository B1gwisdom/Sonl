import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/notifications/in_app_banner.dart';
import 'core/providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

/// 应用根组件：通过 go_router 管理路由与登录守卫。
class SonlApp extends ConsumerWidget {
  const SonlApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    ref.watch(wsInboxBridgeProvider);
    final inbox = ref.watch(chatInboxProvider);
    return MaterialApp.router(
      title: 'Sonl',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      routerConfig: router,
      builder: (context, child) => InboxBannerHost(
        inbox: inbox,
        onOpenConversation: (convId) {
          router.push('/chat/${Uri.encodeComponent(convId)}');
        },
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
