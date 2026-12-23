import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/error_mapper.dart';
import '../../core/providers.dart';
import '../../core/theme/decorations.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/loading_view.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/user.dart';

/// 添加好友：按用户名/昵称搜索用户并发送好友申请。
class AddFriendPage extends ConsumerStatefulWidget {
  const AddFriendPage({super.key});

  @override
  ConsumerState<AddFriendPage> createState() => _AddFriendPageState();
}

class _AddFriendPageState extends ConsumerState<AddFriendPage> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<UserSearchItem> _results = const [];
  bool _searching = false;
  bool _searched = false;
  String? _error;
  final _sending = <String>{};

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => _search(value),
    );
  }

  Future<void> _search(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _results = const [];
        _searched = false;
        _searching = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results =
          await ref.read(userRepositoryProvider).searchUsers(trimmed);
      if (!mounted) return;
      setState(() {
        _results = results;
        _searching = false;
        _searched = true;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searched = true;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searched = true;
        _error = '搜索失败，请稍后重试';
      });
    }
  }

  Future<void> _sendRequest(UserSearchItem item) async {
    final user = item.user;
    final message = await showDialog<String>(
      context: context,
      builder: (_) => _SendRequestDialog(user: user),
    );
    if (message == null || !mounted) return;
    setState(() => _sending.add(user.id));
    try {
      await ref
          .read(friendRepositoryProvider)
          .sendRequest(user.id, message: message);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('好友申请已发送')),
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('发送失败，请稍后重试')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending.remove(user.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('添加好友')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: AppTextField(
                controller: _query,
                fieldKey: const ValueKey('friend-search-input'),
                hint: '输入用户名或昵称搜索',
                prefixIcon: Icons.search_rounded,
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                onSubmitted: _search,
              ),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_searching) return const LoadingView(message: '正在搜索…');
    if (_error != null) {
      return ErrorRetryView(message: _error!, onRetry: () => _search(_query.text));
    }
    if (!_searched) {
      return const EmptyState(
        icon: Icons.person_search_outlined,
        title: '搜索用户',
        description: '输入用户名或昵称，找到好友后发送申请',
      );
    }
    if (_results.isEmpty) {
      return const EmptyState(
        icon: Icons.person_off_outlined,
        title: '没有找到相关用户',
        description: '换一个用户名或昵称试试',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      itemCount: _results.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final item = _results[index];
        final user = item.user;
        final busy = _sending.contains(user.id);
        return Card(
          child: ListTile(
            leading: UserAvatar(
              name: user.displayName,
              avatar: user.avatar,
              online: user.online,
            ),
            title: Text(user.displayName),
            subtitle: Text(
              '@${user.username}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            trailing: item.isFriend
                ? const Chip(label: Text('已是好友'))
                : FilledButton(
                    key: ValueKey('send-request-${user.id}'),
                    onPressed: busy ? null : () => _sendRequest(item),
                    child: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('申请'),
                  ),
          ),
        );
      },
    );
  }
}

class _SendRequestDialog extends StatefulWidget {
  const _SendRequestDialog({required this.user});

  final User user;

  @override
  State<_SendRequestDialog> createState() => _SendRequestDialogState();
}

class _SendRequestDialogState extends State<_SendRequestDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('向 ${widget.user.displayName} 发送好友申请'),
      content: TextField(
        key: const ValueKey('request-message'),
        controller: _controller,
        maxLength: 100,
        decoration: const InputDecoration(hintText: '验证语（可选）'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('confirm-send-request'),
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('发送申请'),
        ),
      ],
    );
  }
}
