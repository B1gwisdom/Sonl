import 'package:flutter/material.dart';

/// 品牌色板：全项目唯一允许出现 `Color(0x...)` 的地方，
/// 页面与组件一律通过 `Theme.of(context)` / `context.tokens` 取色。
abstract final class AppColors {
  // 品牌色
  static const Color primary = Color(0xFFF06292);
  static const Color primarySoft = Color(0xFFFFD9E4);
  static const Color onPrimary = Color(0xFFFFFFFF);

  // 浅色模式
  static const Color background = Color(0xFFFFF6F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFF3E3037);
  static const Color textSecondary = Color(0xFF927C86);
  static const Color divider = Color(0xFFF3DFE7);
  static const Color cloud = Color(0xFFFFE4EE);
  static const Color shadow = Color(0x14F06292);

  // 深色模式
  static const Color darkBackground = Color(0xFF1E1A1D);
  static const Color darkSurface = Color(0xFF2A2428);
  static const Color darkTextPrimary = Color(0xFFF6E9EF);
  static const Color darkTextSecondary = Color(0xFFBBA6B0);
  static const Color darkDivider = Color(0xFF3A3136);
  static const Color darkCloud = Color(0xFF4A3A42);
  static const Color darkShadow = Color(0x33000000);

  // 语义色
  static const Color success = Color(0xFF66BB6A);
  static const Color warning = Color(0xFFFFB74D);
  static const Color danger = Color(0xFFE57373);
}
