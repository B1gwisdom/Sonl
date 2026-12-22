import 'package:flutter/material.dart';

import '../group_member.dart';

/// 头像缺失时用昵称首字作为默认头像。
class GroupAvatar extends StatelessWidget {
  const GroupAvatar({
    super.key,
    required this.name,
    this.avatar,
    this.radius = 20,
  });

  final String name;
  final String? avatar;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final trimmed = name.trim();
    final initials = Text(trimmed.isEmpty ? '?' : trimmed.characters.first);
    final uri = Uri.tryParse(avatar ?? '');
    final hasImage =
        uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
    return CircleAvatar(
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
                errorBuilder: (_, __, ___) => initials,
              ),
            )
          : initials,
    );
  }
}

class GroupMemberTile extends StatelessWidget {
  const GroupMemberTile({
    super.key,
    required this.member,
    this.isCurrent = false,
  });

  final GroupMember member;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: GroupAvatar(name: member.nickname, avatar: member.avatar),
      title: Text(member.nickname),
      subtitle: isCurrent ? const Text('我') : null,
    );
  }
}
