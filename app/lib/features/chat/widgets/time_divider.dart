import 'package:flutter/material.dart';

/// 将时间转换为本地显示文本。
String chatTimeLabel(DateTime time, DateTime now) {
  final local = time.toLocal();
  final today = now.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  final sameDay = local.year == today.year &&
      local.month == today.month &&
      local.day == today.day;
  final date = sameDay ? '今天' : '${local.month}月${local.day}日';
  return '$date $hour:$minute';
}

/// 在每个新的分钟分组前显示时间。
class TimeDivider extends StatelessWidget {
  const TimeDivider({super.key, required this.time, required this.now});

  final DateTime time;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(
          chatTimeLabel(time, now),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ),
    );
  }
}
