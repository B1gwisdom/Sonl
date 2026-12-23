import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/error_mapper.dart';
import '../../core/providers.dart';
import '../../core/theme/decorations.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/loading_view.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/local/models/local_models.dart';
import '../../data/models/conversation.dart';

/// 群聊 Tab：群列表（群名 + 成员数）与创建群聊入口。
class GroupsPage extends ConsumerStatefulWidget {
  const GroupsPage({super.key});

  @override
  ConsumerState<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends ConsumerState<GroupsPage> {
  List<Conversation> _groups = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final groups = await ref.read(conversationRepositoryProvider).listGroups();
      if (!mounted) return;
      final sorted = List<Conversation>.of(groups)
        ..sort((a, b) => b.lastMsgAt.compareTo(a.lastMsgAt));
      setState(() {
        _groups = sorted;
        _loading = false;
        _error = null;
      });
      unawaited(_cache(sorted));
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          if (_groups.isEmpty) _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          if (_groups.isEmpty) _error = '群聊列表加载失败';
        });
      }
    }
  }

  Future<void> _cache(List<Conversation> groups) async {
    try {
      final local = groups
          .map(
            (c) => LocalConversation(
              id: c.id,
              type: 'group',
              name: c.name,
              avatar: c.avatar,
              ownerId: c.ownerId,
              lastMsgAt: c.lastMsgAt,
              createdAt: c.createdAt,
              lastSeq: c.lastSeq,
              unread: c.unread,
              lastMsgPreview: c.lastMessage?.content,
            ),
          )
          .toList(growable: false);
      await ref.read(localMessageRepositoryProvider).upsertConversations(local);
    } catch (_) {
      // 本地缓存失败不影响群列表展示。
    }
  }

  int _memberCount(Conversation group) {
    if (group.members.isNotEmpty) return group.members.length;
    return group.memberIds.length;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              key: const ValueKey('groups-create'),
              onPressed: () async {
                await context.push('/groups/create');
                if (mounted) unawaited(_load(silent: true));
              },
              icon: const Icon(Icons.group_add_outlined),
              label: const Text('创建群聊'),
            ),
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading && _groups.isEmpty) {
      return const LoadingView(message: '正在加载群聊…');
    }
    if (_error != null && _groups.isEmpty) {
      return ErrorRetryView(message: _error!, onRetry: () => _load());
    }
    if (_groups.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 360,
              child: EmptyState(
                icon: Icons.group_outlined,
                title: '还没有群聊',
                description: '点击上方「创建群聊」邀请好友加入',
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _groups.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          final group = _groups[index];
          return Card(
            child: ListTile(
              key: ValueKey('group-${group.id}'),
              leading: UserAvatar(
                name: group.title,
                avatar: group.avatar,
                radius: 24,
              ),
              title: Text(group.title),
              subtitle: Text(
                '成员 ${_memberCount(group)} 人',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                await context.push(
                  '/chat/${group.id}?name=${Uri.encodeComponent(group.title)}',
                );
                if (mounted) unawaited(_load(silent: true));
              },
            ),
          );
        },
      ),
    );
  }
}
