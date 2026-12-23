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
import '../../data/models/user.dart';

/// 联系人 Tab：好友列表（含在线状态）+ 添加好友/好友申请入口。
class ContactsPage extends ConsumerStatefulWidget {
  const ContactsPage({super.key});

  @override
  ConsumerState<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends ConsumerState<ContactsPage> {
  List<User> _friends = const [];
  bool _loading = true;
  String? _error;
  String? _openingId;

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
      final friends = await ref.read(friendRepositoryProvider).listFriends();
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _loading = false;
        _error = null;
      });
      unawaited(_cache(friends));
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          if (_friends.isEmpty) _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          if (_friends.isEmpty) _error = '好友列表加载失败';
        });
      }
    }
  }

  Future<void> _cache(List<User> friends) async {
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      await ref.read(localMessageRepositoryProvider).cacheContacts([
        for (final user in friends)
          LocalContact(
            id: user.id,
            username: user.username,
            nickname: user.nickname,
            avatar: user.avatar,
            bio: user.bio,
            isFriend: true,
            updatedAt: now,
          ),
      ]);
    } catch (_) {
      // 本地缓存失败不影响好友列表展示。
    }
  }

  Future<void> _openChat(User friend) async {
    if (_openingId != null) return;
    setState(() => _openingId = friend.id);
    try {
      final conversation = await ref
          .read(conversationRepositoryProvider)
          .createSingleConversation(friend.id);
      if (!mounted) return;
      context.push(
        '/chat/${conversation.id}?name=${Uri.encodeComponent(friend.displayName)}',
      );
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('打开会话失败，请稍后重试')),
        );
      }
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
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
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  key: const ValueKey('contacts-add'),
                  onPressed: () => context.push('/contacts/add'),
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('添加好友'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('contacts-requests'),
                  onPressed: () => context.push('/contacts/requests'),
                  icon: const Icon(Icons.mark_email_unread_outlined),
                  label: const Text('好友申请'),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading && _friends.isEmpty) {
      return const LoadingView(message: '正在加载好友…');
    }
    if (_error != null && _friends.isEmpty) {
      return ErrorRetryView(message: _error!, onRetry: () => _load());
    }
    if (_friends.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 360,
              child: EmptyState(
                icon: Icons.people_alt_outlined,
                title: '还没有好友',
                description: '点击上方「添加好友」搜索用户名或昵称',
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
        itemCount: _friends.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          final friend = _friends[index];
          return Card(
            child: ListTile(
              key: ValueKey('friend-${friend.id}'),
              leading: UserAvatar(
                name: friend.displayName,
                avatar: friend.avatar,
                online: friend.online,
              ),
              title: Text(friend.displayName),
              subtitle: Text(
                '@${friend.username} · ${friend.online ? '在线' : '离线'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              trailing: _openingId == friend.id
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.chat_bubble_outline_rounded),
              onTap: () => _openChat(friend),
            ),
          );
        },
      ),
    );
  }
}
