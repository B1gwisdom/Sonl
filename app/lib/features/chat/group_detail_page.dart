import 'package:flutter/material.dart';

import 'group_controller.dart';
import 'group_member.dart';
import 'widgets/group_member_tile.dart';

/// 使用聊天页持有的群控制器，退出详情页时不销毁它。
class GroupDetailPage extends StatefulWidget {
  const GroupDetailPage({super.key, required this.controller});

  final GroupController controller;

  @override
  State<GroupDetailPage> createState() => _GroupDetailPageState();
}

class _GroupDetailPageState extends State<GroupDetailPage> {
  bool _busy = false;
  String? _feedback;

  Future<void> _invite() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final friends = await widget.controller.availableFriends();
      if (!mounted) return;
      if (friends.isEmpty) {
        setState(() => _feedback = '没有可邀请的好友');
        return;
      }
      final selected = await showDialog<Set<String>>(
        context: context,
        builder: (context) => _InviteDialog(friends: friends),
      );
      if (!mounted || selected == null || selected.isEmpty) return;
      await widget.controller.invite(selected.toList());
      if (mounted) setState(() => _feedback = '邀请成功');
    } catch (_) {
      if (mounted) setState(() => _feedback = '邀请失败，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出群聊？'),
        content: const Text('确认后你将离开这个群聊。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认退出'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _busy = true);
    try {
      await widget.controller.leave();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _feedback = '退出失败，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final group = widget.controller.group;
        return Scaffold(
          appBar: AppBar(title: const Text('群详情')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      GroupAvatar(
                        name: group.name,
                        avatar: group.avatar,
                        radius: 32,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        group.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text('成员 ${group.members.length} 人'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    if (group.members.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('暂无群成员'),
                      ),
                    for (final member in group.members)
                      GroupMemberTile(
                        member: member,
                        isCurrent: member.id == group.currentUserId,
                      ),
                    ListTile(
                      leading: const Icon(Icons.person_add_alt_1),
                      title: const Text('邀请成员'),
                      enabled: !_busy,
                      onTap: _invite,
                    ),
                  ],
                ),
              ),
              if (_feedback != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_feedback!, textAlign: TextAlign.center),
                ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : _leave,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: const Text('退出群聊'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog({required this.friends});

  final List<GroupMember> friends;

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('选择邀请的好友'),
      content: SizedBox(
        width: 320,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final friend in widget.friends)
              CheckboxListTile(
                title: Text(friend.nickname),
                secondary: GroupAvatar(
                  name: friend.nickname,
                  avatar: friend.avatar,
                ),
                value: _selected.contains(friend.id),
                onChanged: (checked) => setState(() {
                  if (checked == true) {
                    _selected.add(friend.id);
                  } else {
                    _selected.remove(friend.id);
                  }
                }),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.pop(context, _selected),
          child: const Text('确认邀请'),
        ),
      ],
    );
  }
}
