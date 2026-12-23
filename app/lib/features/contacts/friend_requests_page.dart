import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/error_mapper.dart';
import '../../core/providers.dart';
import '../../core/theme/decorations.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/loading_view.dart';
import '../../core/widgets/section_title.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/friend_request.dart';

/// 好友申请：待处理申请支持同意/拒绝，外发申请展示等待状态。
class FriendRequestsPage extends ConsumerStatefulWidget {
  const FriendRequestsPage({super.key});

  @override
  ConsumerState<FriendRequestsPage> createState() => _FriendRequestsPageState();
}

class _FriendRequestsPageState extends ConsumerState<FriendRequestsPage> {
  FriendRequestList _requests =
      const FriendRequestList(incoming: [], outgoing: []);
  bool _loading = true;
  String? _error;
  final _busy = <String>{};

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
      final data = await ref.read(friendRepositoryProvider).listRequests();
      if (!mounted) return;
      setState(() {
        _requests = data;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _error = '好友申请加载失败';
      });
    }
  }

  Future<void> _accept(FriendRequest request) async {
    if (_busy.contains(request.id)) return;
    setState(() => _busy.add(request.id));
    try {
      final result =
          await ref.read(friendRepositoryProvider).acceptRequest(request.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('已同意好友申请'),
          action: SnackBarAction(
            label: '去聊天',
            onPressed: () {
              if (result.conversation.id.isEmpty) return;
              context.push(
                '/chat/${result.conversation.id}?name=${Uri.encodeComponent(result.friend.displayName)}',
              );
            },
          ),
        ),
      );
      await _load(silent: true);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('操作失败，请稍后重试')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(request.id));
    }
  }

  Future<void> _reject(FriendRequest request) async {
    if (_busy.contains(request.id)) return;
    setState(() => _busy.add(request.id));
    try {
      await ref.read(friendRepositoryProvider).rejectRequest(request.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已拒绝好友申请')),
      );
      await _load(silent: true);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('操作失败，请稍后重试')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(request.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('好友申请')),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(message: '正在加载好友申请…');
    if (_error != null) {
      return ErrorRetryView(message: _error!, onRetry: () => _load());
    }
    if (_requests.incoming.isEmpty && _requests.outgoing.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 360,
              child: EmptyState(
                icon: Icons.mark_email_read_outlined,
                title: '暂无好友申请',
                description: '新的申请会出现在这里',
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_requests.incoming.isNotEmpty) ...[
            SectionTitle(title: '收到的申请（${_requests.incoming.length}）'),
            for (final request in _requests.incoming) _incomingTile(request),
          ],
          if (_requests.outgoing.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            SectionTitle(title: '我发出的申请（${_requests.outgoing.length}）'),
            for (final request in _requests.outgoing) _outgoingTile(request),
          ],
        ],
      ),
    );
  }

  Widget _incomingTile(FriendRequest request) {
    final user = request.fromUser;
    final name = user?.displayName ?? request.fromId;
    final busy = _busy.contains(request.id);
    return Card(
      key: ValueKey('request-${request.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: UserAvatar(
                name: name,
                avatar: user?.avatar,
                online: user?.online,
              ),
              title: Text(name),
              subtitle: Text(
                user == null ? '@未知用户' : '@${user.username}',
              ),
            ),
            if (request.message?.trim().isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text('“${request.message!.trim()}”'),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: ValueKey('reject-${request.id}'),
                  onPressed: busy ? null : () => _reject(request),
                  child: const Text('拒绝'),
                ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton(
                  key: ValueKey('accept-${request.id}'),
                  onPressed: busy ? null : () => _accept(request),
                  child: const Text('同意'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _outgoingTile(FriendRequest request) {
    final user = request.toUser;
    final name = user?.displayName ?? request.toId;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: ListTile(
        leading: UserAvatar(name: name, avatar: user?.avatar),
        title: Text(name),
        subtitle: Text(
          request.message?.trim().isNotEmpty == true
              ? '验证语：${request.message!.trim()}'
              : '等待对方同意',
        ),
        trailing: const Chip(label: Text('等待同意')),
      ),
    );
  }
}
