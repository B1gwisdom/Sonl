import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// 通用头像：支持网络图片、内置头像标识与首字占位；可叠加在线状态点。
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.avatar,
    this.radius = 22,
    this.online,
  });

  final String name;
  final String? avatar;
  final double radius;
  final bool? online;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? '?' : trimmed.characters.first;
    final url = Uri.tryParse(avatar ?? '');
    final hasImage = url != null &&
        (url.scheme == 'http' || url.scheme == 'https') &&
        url.host.isNotEmpty;

    final avatarWidget = CircleAvatar(
      radius: radius,
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onPrimaryContainer,
      child: hasImage
          ? ClipOval(
              child: Image.network(
                avatar!,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Text(
                  initial,
                  style: TextStyle(fontSize: radius * 0.8),
                ),
              ),
            )
          : Text(
              initial,
              style: TextStyle(
                fontSize: radius * 0.8,
                fontWeight: FontWeight.w600,
              ),
            ),
    );

    if (online == null) return avatarWidget;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatarWidget,
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: radius * 0.55,
            height: radius * 0.55,
            decoration: BoxDecoration(
              color: online! ? AppColors.success : colors.outline,
              shape: BoxShape.circle,
              border: Border.all(color: colors.surface, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}
