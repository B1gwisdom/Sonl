import 'package:flutter/material.dart';

import 'colors.dart';

/// 圆角令牌。
abstract final class AppRadii {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24; // 卡片标准圆角
  static const double pill = 999;
}

/// 间距令牌（4 的倍数体系）。
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  static const EdgeInsets page = EdgeInsets.symmetric(horizontal: lg);
}

/// 阴影令牌：粉色柔和投影，避免各页各写一套。
abstract final class AppShadows {
  static const List<BoxShadow> card = [
    BoxShadow(color: AppColors.shadow, blurRadius: 20, offset: Offset(0, 8)),
  ];

  static const List<BoxShadow> darkCard = [
    BoxShadow(color: AppColors.darkShadow, blurRadius: 16, offset: Offset(0, 6)),
  ];
}
