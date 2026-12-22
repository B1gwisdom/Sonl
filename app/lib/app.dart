import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/home/home_page.dart';

/// 应用根组件：主题统一由 `core/theme/app_theme.dart` 提供，
/// B5 起在此切换为 `MaterialApp.router`。
class SonlApp extends StatelessWidget {
  const SonlApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sonl',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: const HomePage(),
    );
  }
}
