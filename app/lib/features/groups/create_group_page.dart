import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/error_mapper.dart';
import '../../core/providers.dart';
import '../../core/theme/decorations.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/loading_view.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/user.dart';

/// 创建群聊：填写群名并勾选至少 1 位好友。
class CreateGroupPage extends ConsumerStatefulWidget {
  const CreateGroupPage({super.key});

  @override
  ConsumerState<CreateGroupPage> createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends ConsumerState<CreateGroupPage> {
  final _name = TextEditingController();
  final _selected = <String>{};
  List<User> _friends = const [];
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final friends = await ref.read(friendRepositoryProvider).listFriends();
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '好友列表加载失败';
        });
      }
    }
  }

  bool get _canSubmit =>
      !_submitting &&
      _name.text.trim().isNotEmpty &&
      _name.text.trim().length <= 30 &&
      _selected.isNotEmpty;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _submitting = true);
    try {
      final conversation = await ref
          .read(conversationRepositoryProvider)
          .createGroupConversation(
            name: _name.text.trim(),
            memberIds: _selected.toList(),
          );
      if (!mounted) return;
      if (context.canPop()) {
        context.pop();
      }
      context.push(
        '/chat/${conversation.id}?name=${Uri.encodeComponent(conversation.title)}',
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
          const SnackBar(content: Text('创建群聊失败，请稍后重试')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('创建群聊')),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(message: '正在加载好友…');
    if (_error != null) {
      return ErrorRetryView(message: _error!, onRetry: _load);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppTextField(
            controller: _name,
            fieldKey: const ValueKey('group-name'),
            label: '群名称',
            hint: '1-30 个字符',
            prefixIcon: Icons.group_outlined,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Row(
            children: [
              Text(
                '选择好友（已选 ${_selected.length} 人）',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Expanded(
          child: _friends.isEmpty
              ? const EmptyState(
                  icon: Icons.people_outline,
                  title: '暂无可邀请的好友',
                  description: '先添加好友后再创建群聊',
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  itemCount: _friends.length,
                  itemBuilder: (context, index) {
                    final friend = _friends[index];
                    return CheckboxListTile(
                      key: ValueKey('group-friend-${friend.id}'),
                      value: _selected.contains(friend.id),
                      onChanged: _submitting
                          ? null
                          : (checked) => setState(() {
                              if (checked == true) {
                                _selected.add(friend.id);
                              } else {
                                _selected.remove(friend.id);
                              }
                            }),
                      secondary: UserAvatar(
                        name: friend.displayName,
                        avatar: friend.avatar,
                        online: friend.online,
                      ),
                      title: Text(friend.displayName),
                      subtitle: Text('@${friend.username}'),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('group-create-submit'),
              onPressed: _canSubmit ? _submit : null,
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('创建群聊'),
            ),
          ),
        ),
      ],
    );
  }
}
