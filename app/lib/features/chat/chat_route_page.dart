import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/error_mapper.dart';
import '../../core/providers.dart';
import '../../core/widgets/loading_view.dart';
import '../../core/ws/ws_client.dart';
import '../../data/models/conversation.dart';
import '../../data/models/message.dart';
import '../auth/auth_controller.dart';
import 'chat_controller.dart';
import 'chat_history_sync.dart';
import 'chat_message.dart';
import 'chat_page.dart';
import 'group_member.dart';
import 'group_repository.dart';
import 'group_repository_impl.dart';
import 'notifiers/chat_inbox.dart';
import 'notifiers/message_notice.dart';
import 'ws_chat_transport.dart';

/// 真实聊天路由页：加载历史与会话元数据、创建 WS 传输、断线重连后按 afterSeq 补拉。
class ChatRoutePage extends ConsumerStatefulWidget {
  const ChatRoutePage({super.key, required this.convId, this.initialName});

  final String convId;
  final String? initialName;

  @override
  ConsumerState<ChatRoutePage> createState() => _ChatRoutePageState();
}

class _ChatRoutePageState extends ConsumerState<ChatRoutePage> {
  late final WsClient _wsClient;
  late final WsChatTransport _transport;
  late final ChatHistorySync _sync;
  late final ChatInbox _inbox;
  ChatController? _controller;
  StreamSubscription<void>? _reconnectSub;
  StreamSubscription<MessageNotice>? _inboxSub;
  final List<ChatMessage> _pendingIncoming = [];
  final Map<String, ChatSenderProfile> _membersById = {};
  String? _previousViewing;
  bool _loading = true;
  String? _error;
  String _currentUserId = '';
  String _title = '';
  List<ChatMessage> _initialMessages = const [];
  ChatGroup? _group;
  GroupRepository? _groupRepository;

  @override
  void initState() {
    super.initState();
    _wsClient = ref.read(wsClientProvider);
    _currentUserId = ref.read(authControllerProvider).user?.id ?? '';
    _title = widget.initialName ?? widget.convId;
    _inbox = ref.read(chatInboxProvider);
    _previousViewing = _inbox.unread.viewingConversation;
    _inbox.setViewing(widget.convId);
    _inboxSub = _inbox.events.listen(_onInboxNotice);
    _transport = WsChatTransport(
      client: _wsClient,
      convId: widget.convId,
      currentUserId: _currentUserId,
      resolveSender: _resolveSender,
    );
    _sync = ChatHistorySync(
      repository: ref.read(conversationRepositoryProvider),
      convId: widget.convId,
    );
    _reconnectSub = _transport.reconnects.listen(
      (_) => unawaited(_pullAfterReconnect()),
    );
    unawaited(_loadHistory());
  }

  @override
  void dispose() {
    unawaited(_reconnectSub?.cancel());
    unawaited(_inboxSub?.cancel());
    _transport.dispose();
    if (_inbox.unread.viewingConversation == widget.convId) {
      _inbox.setViewing(_previousViewing);
    }
    super.dispose();
  }

  void _onInboxNotice(MessageNotice notice) {
    if (notice.convId != widget.convId) return;
    final controller = _controller;
    if (controller != null) {
      controller.receiveMessage(notice.message);
    } else {
      _pendingIncoming.add(notice.message);
    }
  }

  ChatSenderProfile? _resolveSender(String senderId) {
    final profile = _membersById[senderId];
    if (profile != null) return profile;
    if (senderId == _currentUserId) return null;
    if (_group == null) return ChatSenderProfile(nickname: _title);
    return null;
  }

  ChatMessage _toChatMessage(Message message) {
    final profile = _resolveSender(message.senderId);
    return ChatMessage.fromProtocol(
      message,
      currentUserId: _currentUserId,
      senderNickname: profile?.nickname,
      senderAvatar: profile?.avatar,
    );
  }

  Future<List<Conversation>> _loadConversations() async {
    try {
      return await ref.read(conversationRepositoryProvider).listConversations();
    } catch (_) {
      return const [];
    }
  }

  void _applyConversationMetadata(Conversation? conversation) {
    _membersById.clear();
    _group = null;
    _groupRepository = null;
    if (conversation == null) return;
    _title = conversation.title;
    for (final member in conversation.members) {
      _membersById[member.id] = ChatSenderProfile(
        nickname: member.displayName,
        avatar: member.avatar,
      );
    }
    final peer = conversation.peer;
    if (peer != null) {
      _membersById[peer.id] = ChatSenderProfile(
        nickname: peer.displayName,
        avatar: peer.avatar,
      );
    }
    if (!conversation.isGroup) return;
    final members = conversation.members.isNotEmpty
        ? conversation.members
              .map(
                (user) => GroupMember(
                  id: user.id,
                  nickname: user.displayName,
                  avatar: user.avatar,
                ),
              )
              .toList(growable: false)
        : [
            for (final id in conversation.memberIds)
              GroupMember(
                id: id,
                nickname: id == _currentUserId ? '我' : id,
              ),
          ];
    final group = ChatGroup(
      id: conversation.id,
      name: conversation.title,
      currentUserId: _currentUserId,
      avatar: conversation.avatar,
      members: members,
    );
    _group = group;
    _groupRepository = ApiGroupRepository(
      conversations: ref.read(conversationRepositoryProvider),
      friends: ref.read(friendRepositoryProvider),
      initialGroup: group,
    );
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final conversations = await _loadConversations();
      final messages = await ref
          .read(conversationRepositoryProvider)
          .listMessages(widget.convId, limit: 30);
      if (!mounted) return;
      final conversation = conversations
          .where((item) => item.id == widget.convId)
          .firstOrNull;
      _applyConversationMetadata(conversation);
      final maxSeq = messages.isEmpty
          ? 0
          : messages.map((message) => message.seq).reduce(max);
      if (messages.isNotEmpty) _transport.updateLastSeq(maxSeq);
      final converted = messages.map(_toChatMessage).toList(growable: false);
      setState(() {
        _initialMessages = converted;
        _loading = false;
        _error = null;
      });
      if (maxSeq > 0) {
        _inbox.unread.clear(widget.convId);
        unawaited(_markRead(maxSeq));
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '消息加载失败';
      });
    }
  }

  Future<void> _markRead(int seq) async {
    try {
      await ref.read(conversationRepositoryProvider).markRead(
        widget.convId,
        seq,
      );
    } catch (_) {
      // 已读上报失败不打断聊天。
    }
  }

  Future<void> _pullAfterReconnect() async {
    if (_loading) return;
    try {
      final pulled = await _sync.pullAfter(_transport.lastSeq);
      if (!mounted || pulled.isEmpty) return;
      for (final message in pulled) {
        _transport.updateLastSeq(message.seq);
        final chatMessage = _toChatMessage(message);
        final controller = _controller;
        if (controller != null) {
          controller.receiveMessage(chatMessage);
        } else {
          _pendingIncoming.add(chatMessage);
        }
      }
    } catch (_) {
      // 补拉失败不打断当前会话，等待下次重连再次触发。
    }
  }

  void _bindController(ChatController controller) {
    _controller = controller;
    if (_pendingIncoming.isEmpty) return;
    final pending = List<ChatMessage>.of(_pendingIncoming);
    _pendingIncoming.clear();
    for (final message in pending) {
      controller.receiveMessage(message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(_title)),
        body: const LoadingView(message: '正在加载消息…'),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: Text(_title)),
        body: ErrorRetryView(
          message: _error!,
          onRetry: () => unawaited(_loadHistory()),
        ),
      );
    }
    return ChatPage(
      key: ValueKey('chat-${widget.convId}'),
      convId: widget.convId,
      peerNickname: _title,
      initialMessages: _initialMessages,
      createTransport: () => _transport,
      wsClient: _wsClient,
      group: _group,
      groupRepository: _groupRepository,
      onControllerReady: _bindController,
    );
  }
}
