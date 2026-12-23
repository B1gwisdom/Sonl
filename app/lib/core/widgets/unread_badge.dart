import 'package:flutter/material.dart';

/// 通用未读角标：超过 99 显示 99+。
class AppUnreadBadge extends StatelessWidget {
  const AppUnreadBadge({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Badge(
      isLabelVisible: count > 0,
      label: Text(count > 99 ? '99+' : '$count'),
      child: child,
    );
  }
}
