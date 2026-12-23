import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/error_mapper.dart';
import '../../core/providers.dart';
import '../../core/widgets/loading_view.dart';
import '../../core/ws/presence_handler.dart';
import '../../core/ws/ws_client.dart';
import '../../data/local/models/local_models.dart';
import '../../data/models/conversation.dart';
import '../../data/models/message.dart';
import '../../data/repositories/local_message_repository.dart';
import '../auth/auth_controller.dart';
import 'chat_activity_provider.dart';
import 'chat_controller.dart';
import 'chat_history_page.dart';
import 'chat_history_sync.dart';
import 'chat_message.dart';
import 'chat_page.dart';
import 'chat_transport.dart';
import 'group_member.dart';
import 'group_repository.dart';
import 'group_repository_impl.dart';
import 'notifiers/chat_inbox.dart';
import 'notifiers/message_notice.dart';
import 'ws_chat_transport.dart';

/// 真实聊天路由页：加载本地/远端历史、创建 WS 传输、落库与断线补拉。
class ChatRoutePage extends StatelessWidget {
  const ChatRoutePage({
    super.key,
    required this.convId,
    this.initialName,
    this.initialMessageId,
  });

  final String convId;
  final String? initialName;

  /// 搜索跳转定位的消息标识（服务端 id 或 clientMsgId）。
  final String? initialMessageId;

  @override
  Widget build(BuildContext context) => _ChatRouteContent(
    key: ValueKey(convId),
    convId: convId,
    initialName: initialName,
    initialMessageId: initialMessageId,
  );
}

class _ChatRouteContent extends ConsumerStatefulWidget {
  const _ChatRouteContent({
    super.key,
    required this.convId,
    this.initialName,
    this.initialMessageId,
  });
  final String convId;
  final String? initialName;
  final String? initialMessageId;

  @override
  ConsumerState<_ChatRouteContent> createState() => _ChatRoutePageState();
}

class _ChatRoutePageState extends ConsumerState<_ChatRouteContent> {
  late final WsClient _wsClient;
  late final WsChatTransport _transport;
  late final ChatHistorySync _sync;
  late final ChatInbox _inbox;
  late final LocalMessageRepository _local;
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
  String _peerId = '';
  List<ChatMessage> _initialMessages = const [];
  ChatGroup? _group;
  GroupRepository? _groupRepository;

  @override
  void initState() {
    super.initState();
    _wsClient = ref.read(wsClientProvider);
    _local = ref.read(localMessageRepositoryProvider);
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

  LocalMessage _toLocalMessage(Message message) {
    return LocalMessage(
      clientMsgId: message.clientMsgId ?? message.id,
      id: message.id,
      convId: message.convId,
      senderId: message.senderId,
      seq: message.seq,
      type: message.type,
      content: message.content,
      createdAt: message.createdAt,
      status: 'sent',
      syncState: 0,
    );
  }

  ChatMessage _fromLocalMessage(LocalMessage message) {
    final profile = _resolveSender(message.senderId);
    final status = switch (message.status) {
      'failed' => MessageStatus.failed,
      'sending' => MessageStatus.sending,
      _ => MessageStatus.sent,
    };
    return ChatMessage(
      id: message.clientMsgId,
      content: message.content,
      createdAt: DateTime.fromMillisecondsSinceEpoch(message.createdAt),
      isMine: message.senderId == _currentUserId,
      status: status,
      clientMsgId: message.clientMsgId,
      serverId: message.id,
      seq: message.seq > 0 ? message.seq : null,
      senderId: message.senderId,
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

  Future<List<LocalMessage>> _safeLocalPage() async {
    try {
      return await _local.pageLocal(widget.convId, limit: 100);
    } catch (_) {
      return const [];
    }
  }

  Future<void> _safeUpsert(List<LocalMessage> messages) async {
    if (messages.isEmpty) return;
    try {
      await _local.upsertFromServer(messages);
    } catch (_) {
      // 本地库不可用时仍可在线聊天。
    }
  }

  void _applyConversationMetadata(Conversation? conversation) {
    _membersById.clear();
    _group = null;
    _groupRepository = null;
    if (conversation == null) return;
    _title = conversation.title;
    for (final member in conversation.members) {
      ref
          .read(chatActivityProvider)
          .registerName(conversation.id, member.id, member.displayName);
      _membersById[member.id] = ChatSenderProfile(
        nickname: member.displayName,
        avatar: member.avatar,
      );
    }
    final peer = conversation.peer;
    if (peer != null) {
      _peerId = peer.id;
      final presence = ref.read(chatActivityProvider).presence;
      if (presence.status(peer.id) == PresenceStatus.unknown) {
        presence.update(peer.id, peer.online);
      }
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
              GroupMember(id: id, nickname: id == _currentUserId ? '我' : id),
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
      if (!mounted) return;
      final conversation = conversations
          .where((item) => item.id == widget.convId)
          .firstOrNull;
      _applyConversationMetadata(conversation);

      var local = await _safeLocalPage();
      if (!mounted) return;
      String? restError;
      List<ChatMessage>? remoteFallback;
      try {
        final server = await ref
            .read(conversationRepositoryProvider)
            .listMessages(widget.convId, limit: 30);
        await _safeUpsert(server.map(_toLocalMessage).toList(growable: false));
        local = await _safeLocalPage();
        if (local.isEmpty) {
          remoteFallback = server.map(_toChatMessage).toList(growable: false);
        }
      } on ApiException catch (error) {
        restError = error.message;
      } catch (_) {
        restError = '消息加载失败';
      }
      if (!mounted) return;
      if (restError != null && local.isEmpty) {
        setState(() {
          _loading = false;
          _error = restError;
        });
        return;
      }

      var maxSeq = 0;
      for (final message in local) {
        if (message.seq > maxSeq) maxSeq = message.seq;
      }
      if (maxSeq > 0) _transport.updateLastSeq(maxSeq);
      final converted = local.isEmpty && remoteFallback != null
          ? remoteFallback
          : local.map(_fromLocalMessage).toList(growable: false);
      for (final message in converted) {
        if (message.seq != null) _transport.updateLastSeq(message.seq!);
      }
      setState(() {
        _initialMessages = converted;
        _loading = false;
        _error = null;
      });
      _inbox.unread.clear(widget.convId);
      unawaited(_clearLocalUnread());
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

  /// 优先使用服务端游标，离线时退回 D 的本地分页。
  Future<ChatHistoryPage> _loadOlder(int beforeSeq) async {
    const limit = 50;
    final convId = widget.convId;
    final repository = ref.read(conversationRepositoryProvider);
    List<LocalMessage> local = const [];
    try {
      local = await _local.pageLocal(
        convId,
        beforeSeq: beforeSeq,
        limit: limit,
      );
    } catch (_) {
      // 本地库不可用时仍尝试远端。
    }
    List<Message>? remote;
    try {
      remote = await repository.listMessages(
        convId,
        beforeSeq: beforeSeq,
        limit: limit,
      );
      await _safeUpsert(remote.map(_toLocalMessage).toList());
    } catch (_) {
      if (local.isEmpty) rethrow;
    }
    final bySeq = <int, ChatMessage>{
      for (final m in local)
        if (m.seq > 0 && m.seq < beforeSeq) m.seq: _fromLocalMessage(m),
      if (remote != null)
        for (final m in remote)
          if (m.seq > 0 && m.seq < beforeSeq) m.seq: _toChatMessage(m),
    };
    final messages = bySeq.values.toList()
      ..sort((a, b) => a.seq!.compareTo(b.seq!));
    final page = messages.length > limit
        ? messages.sublist(messages.length - limit)
        : messages;
    return ChatHistoryPage(
      messages: page,
      hasMore: page.isNotEmpty && page.first.seq! > 1,
    );
  }

  Future<void> _clearLocalUnread() async {
    try {
      await _local.clearUnread(widget.convId);
    } catch (_) {
      // 本地未读清理失败不影响在线状态。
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

  void _onSending(ChatMessage message) {
    final clientMsgId = message.clientMsgId ?? message.id;
    final local = LocalMessage(
      clientMsgId: clientMsgId,
      id: message.serverId,
      convId: widget.convId,
      senderId: _currentUserId,
      content: message.content,
      createdAt: message.createdAt.millisecondsSinceEpoch,
      status: 'sending',
      syncState: 1,
    );
    unawaited(() async {
      try {
        await _local.insertSending(local);
      } catch (_) {
        // 本地写入失败不阻塞发送。
      }
    }());
  }

  void _onAcked(ChatMessage message, ChatAck ack) {
    unawaited(() async {
      try {
        final createdAt = ack.createdAt.millisecondsSinceEpoch;
        await _local.markAcked(
          ack.clientMsgId,
          id: ack.messageId,
          seq: ack.seq,
          createdAt: createdAt,
        );
        await _local.recordOutgoing(
          convId: widget.convId,
          preview: message.content,
          createdAt: createdAt,
          seq: ack.seq,
        );
      } catch (_) {
        // 本地落库失败不影响已确认的消息展示。
      }
    }());
  }

  void _onFailed(ChatMessage message) {
    final clientMsgId = message.clientMsgId ?? message.id;
    unawaited(() async {
      try {
        await _local.markFailed(clientMsgId);
      } catch (_) {
        // 忽略本地状态写入失败。
      }
    }());
  }

  void _onReceived(ChatMessage message) {
    final clientMsgId = message.clientMsgId ?? message.serverId ?? message.id;
    final seq = message.seq ?? 0;
    final local = LocalMessage(
      clientMsgId: clientMsgId,
      id: message.serverId ?? message.id,
      convId: widget.convId,
      senderId: message.senderId ?? (message.isMine ? _currentUserId : ''),
      seq: seq,
      content: message.content,
      createdAt: message.createdAt.millisecondsSinceEpoch,
      status: 'sent',
      syncState: 0,
    );
    final viewing = _inbox.unread.viewingConversation == widget.convId;
    unawaited(() async {
      try {
        await _local.upsertFromServer([local]);
        if (viewing || message.isMine) {
          await _local.recordOutgoing(
            convId: widget.convId,
            preview: message.content,
            createdAt: message.createdAt.millisecondsSinceEpoch,
            seq: seq,
          );
        } else {
          await _local.recordIncoming(
            convId: widget.convId,
            preview: message.content,
            createdAt: message.createdAt.millisecondsSinceEpoch,
            seq: seq,
          );
        }
      } catch (_) {
        // 忽略本地持久化异常。
      }
    }());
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
      loadOlder: _loadOlder,
      createTransport: () => _transport,
      wsClient: _wsClient,
      activity: ref.watch(chatActivityProvider),
      peerUserId: _peerId,
      group: _group,
      groupRepository: _groupRepository,
      onControllerReady: _bindController,
      onSending: _onSending,
      onAcked: _onAcked,
      onFailed: _onFailed,
      onReceived: _onReceived,
      highlightMessageId: widget.initialMessageId,
      onSearch: () =>
          context.push('/search?convId=${Uri.encodeComponent(widget.convId)}'),
    );
  }
}
