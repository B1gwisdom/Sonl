import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/error_mapper.dart';
import '../../core/providers.dart';
import '../../core/theme/decorations.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/loading_view.dart';
import '../../core/widgets/unread_badge.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/local/models/local_models.dart';
import '../../data/models/conversation.dart';
import '../chat/notifiers/chat_inbox.dart';

class _ConversationTileData {
  const _ConversationTileData({
    required this.id,
    required this.title,
    required this.avatar,
    required this.isGroup,
    required this.preview,
    required this.timeMs,
    required this.unread,
  });

  final String id;
  final String title;
  final String? avatar;
  final bool isGroup;
  final String? preview;
  final int timeMs;
  final int unread;
}

/// 会话列表：按最后消息时间倒序，展示最后消息、时间与未读角标。
class ConversationListPage extends ConsumerStatefulWidget {
  const ConversationListPage({super.key});

  @override
  ConsumerState<ConversationListPage> createState() =>
      _ConversationListPageState();
}

class _ConversationListPageState extends ConsumerState<ConversationListPage> {
  late final ChatInbox _inbox;
  List<_ConversationTileData> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _inbox = ref.read(chatInboxProvider);
    _inbox.addListener(_onInboxChanged);
    unawaited(_load());
  }

  @override
  void dispose() {
    _inbox.removeListener(_onInboxChanged);
    super.dispose();
  }

  void _onInboxChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final conversations =
          await ref.read(conversationRepositoryProvider).listConversations();
      final sorted = List<Conversation>.of(conversations)
        ..sort((a, b) {
          final byTime = b.lastMsgAt.compareTo(a.lastMsgAt);
          return byTime != 0 ? byTime : b.createdAt.compareTo(a.createdAt);
        });
      if (!mounted) return;
      _inbox.unread.syncCounts({
        for (final conversation in conversations)
          conversation.id: conversation.unread,
      });
      setState(() {
        _items = sorted.map(_fromConversation).toList(growable: false);
        _loading = false;
        _error = null;
      });
      unawaited(_cache(sorted));
    } on ApiException catch (error) {
      await _fallbackToLocal(error.message, silent: silent);
    } catch (_) {
      await _fallbackToLocal('会话列表加载失败', silent: silent);
    }
  }

  Future<void> _fallbackToLocal(String message, {bool silent = false}) async {
    try {
      final local =
          await ref.read(localMessageRepositoryProvider).listConversations();
      if (!mounted) return;
      if (local.isNotEmpty) {
        final sorted = List<LocalConversation>.of(local)
          ..sort((a, b) => b.lastMsgAt.compareTo(a.lastMsgAt));
        _inbox.unread.syncCounts({
          for (final conversation in local) conversation.id: conversation.unread,
        });
        setState(() {
          _items = sorted.map(_fromLocal).toList(growable: false);
          _loading = false;
          _error = null;
        });
        return;
      }
    } catch (_) {
      // 本地缓存不可用时直接展示错误态。
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!silent || _items.isEmpty) _error = message;
    });
  }

  Future<void> _cache(List<Conversation> conversations) async {
    try {
      final local = conversations
          .map(
            (c) => LocalConversation(
              id: c.id,
              type: c.type,
              name: c.isGroup ? c.name : c.title,
              avatar: c.displayAvatar,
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
      // 本地库不可用时不阻塞列表展示。
    }
  }

  _ConversationTileData _fromConversation(Conversation c) {
    return _ConversationTileData(
      id: c.id,
      title: c.title,
      avatar: c.displayAvatar,
      isGroup: c.isGroup,
      preview: c.lastMessage?.content,
      timeMs: c.lastMsgAt,
      unread: c.unread,
    );
  }

  _ConversationTileData _fromLocal(LocalConversation c) {
    return _ConversationTileData(
      id: c.id,
      title: c.name?.trim().isNotEmpty == true ? c.name! : (c.isGroup ? '群聊' : '会话'),
      avatar: c.avatar,
      isGroup: c.isGroup,
      preview: c.lastMsgPreview,
      timeMs: c.lastMsgAt,
      unread: c.unread,
    );
  }

  String _timeLabel(int milliseconds) {
    if (milliseconds <= 0) return '';
    final time = DateTime.fromMillisecondsSinceEpoch(milliseconds).toLocal();
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    final sameDay =
        time.year == now.year && time.month == now.month && time.day == now.day;
    return sameDay
        ? '${two(time.hour)}:${two(time.minute)}'
        : '${time.month}/${time.day}';
  }

  Future<void> _open(_ConversationTileData item) async {
    final name = Uri.encodeComponent(item.title);
    await context.push('/chat/${item.id}?name=$name');
    if (mounted) unawaited(_load(silent: true));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _items.isEmpty) {
      return const LoadingView(message: '正在加载会话…');
    }
    if (_error != null && _items.isEmpty) {
      return ErrorRetryView(message: _error!, onRetry: () => _load());
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: 360,
              child: EmptyState(
                icon: Icons.chat_bubble_outline_rounded,
                title: '还没有会话',
                description: '去联系人页添加好友，开始第一段对话吧',
                actionLabel: '去联系人',
                onAction: () => context.go('/contacts'),
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.lg),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (context, index) {
          final item = _items[index];
          return Card(
            key: ValueKey('conversation-${item.id}'),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              leading: UserAvatar(
                name: item.title,
                avatar: item.avatar,
                radius: 24,
              ),
              title: Row(
                children: [
                  if (item.isGroup) ...[
                    Icon(
                      Icons.group_rounded,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  Expanded(
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              subtitle: Text(
                item.preview?.replaceAll('\n', ' ') ?? '暂无消息',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _timeLabel(item.timeMs),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  AppUnreadBadge(
                    count: _inbox.unread.count(item.id),
                    child: const SizedBox(width: 8, height: 8),
                  ),
                ],
              ),
              onTap: () => unawaited(_open(item)),
            ),
          );
        },
      ),
    );
  }
}
