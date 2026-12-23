import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import '../../core/ws/presence_handler.dart';
import '../../core/ws/ws_client.dart';
import '../../rive/sonl_rive_view.dart';
import 'chat_activity.dart';
import 'chat_controller.dart';
import 'chat_history_page.dart';
import 'chat_message.dart';
import 'chat_stress_demo.dart';
import 'chat_transport.dart';
import 'group_controller.dart';
import 'group_detail_page.dart';
import 'group_member.dart';
import 'group_repository.dart';
import 'inbox_demo_page.dart';
import 'mock_chat_transport.dart';
import 'notifiers/chat_inbox.dart';
import 'widgets/chat_input_bar.dart';
import 'widgets/group_message_bubble.dart';
import 'widgets/message_bubble.dart';
import 'widgets/mock_connection_banner.dart';
import 'widgets/time_divider.dart';
import 'widgets/typing_indicator.dart';
import 'widgets/ws_connection_banner.dart';

/// 单聊页面。演示时使用内存传输，集成时可传入其他实现。
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.convId,
    this.peerNickname = '云朵二号',
    this.createTransport,
    this.group,
    this.groupRepository,
    this.onLeftGroup,
    this.inbox,
    this.onSimulateIncoming,
    this.onSimulateOther,
    this.initialMessages,
    this.wsClient,
    this.onControllerReady,
    this.onSending,
    this.onAcked,
    this.onFailed,
    this.onReceived,
    this.highlightMessageId,
    this.onSearch,
    this.loadOlder,
    this.activity,
    this.peerUserId = 'peer',
    this.enableSendAnimation = true,
  }) : assert(group == null || groupRepository != null);

  final String convId;
  final String peerNickname;
  final ChatTransport Function()? createTransport;
  final ChatGroup? group;
  final GroupRepository? groupRepository;
  final ValueChanged<String>? onLeftGroup;
  final ChatInbox? inbox;
  final VoidCallback? onSimulateIncoming;
  final VoidCallback? onSimulateOther;

  /// 进入页面时的历史消息（真实路由从 REST 拉取）；为空时模拟传输使用示例消息。
  final List<ChatMessage>? initialMessages;

  /// 真实 WS 客户端，传入时在页面顶部显示连接状态提示。
  final WsClient? wsClient;

  /// 控制器创建完成后的回调，供路由页在重连补拉时注入消息。
  final ValueChanged<ChatController>? onControllerReady;

  /// 本地落库钩子，由真实路由页注入。
  final ChatMessageHook? onSending;
  final ChatAckHook? onAcked;
  final ChatMessageHook? onFailed;
  final ChatMessageHook? onReceived;

  /// 从搜索跳转时高亮并滚动定位到的消息（匹配 id / clientMsgId / serverId）。
  final String? highlightMessageId;

  /// 会话内搜索入口回调。
  final VoidCallback? onSearch;
  final LoadChatHistory? loadOlder;
  final ChatActivity? activity;
  final String peerUserId;
  final bool enableSendAnimation;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _highlightKey = GlobalKey();
  late final ChatController _controller;
  StreamSubscription<dynamic>? _inboxSubscription;
  GroupController? _groupController;
  int _simulatedSender = 0;
  int _lastCount = 0;
  bool _canSend = false;
  String? _simulationNotice;
  bool _loadingHistory = false;
  bool _historyAvailable = true;
  bool _showJump = false;
  bool _sendingFromInput = false;
  String? _historyError;
  int _sendPulse = 0;
  bool _pulseVisible = false;
  Timer? _pulseTimer;
  late final ChatActivity _activity;
  final _viewportKey = GlobalKey();
  final _visibleKeys = <String, GlobalKey>{};
  final _messageById = <String, ChatMessage>{};
  int? _oldestSequence;
  Timer? _typingTimer;
  DateTime? _lastTyping;
  bool _typing = false;
  bool _readScheduled = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _activity =
        widget.activity ?? ChatActivity(transport: MockActivityTransport());
    _activity.addListener(_onActivity);
    if (widget.group case final group?) {
      _groupController = GroupController(
        group: group,
        repository: widget.groupRepository!,
      );
    }
    final transport = widget.createTransport?.call() ?? MockChatTransport();
    _controller = ChatController(
      convId: widget.convId,
      transport: transport,
      initialMessages:
          widget.initialMessages ??
          (transport is MockChatTransport ? _examples() : null),
      onSending: widget.onSending,
      onAcked: (message, ack) {
        widget.onAcked?.call(message, ack);
        _showSendSuccess();
      },
      onFailed: widget.onFailed,
      onReceived: widget.onReceived,
    );
    widget.onControllerReady?.call(_controller);
    _lastCount = _controller.messages.length;
    _indexMessages();
    _controller.addListener(_onMessagesChanged);
    _scroll.addListener(_onScroll);
    if (widget.highlightMessageId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_revealHighlighted());
      });
    }
    final inbox = widget.inbox;
    if (inbox != null) {
      _inboxSubscription = inbox.events.listen((notice) {
        if (notice.convId == widget.convId) {
          _controller.receiveMessage(notice.message);
        }
      });
    }
  }

  List<ChatMessage> _examples() {
    final now = DateTime.now();
    final peers = _groupController?.group.members
        .where((member) => member.id != _groupController!.group.currentUserId)
        .toList();
    const examples = [
      ('嗨，今天的课程结束了吗？', false, 12),
      ('刚结束！我准备去图书馆。', true, 10),
      ('好呀，我们一起去吧。', false, 8),
      ('可以，我先整理一下笔记。', true, 6),
      ('我在门口等你～', false, 4),
      ('收到，马上来！', true, 3),
    ];
    return [
      for (var i = 0; i < examples.length; i++)
        ChatMessage(
          id: 'sample-$i',
          content: examples[i].$1,
          isMine: examples[i].$2,
          senderId: peers != null && peers.isNotEmpty
              ? peers[(i ~/ 2) % peers.length].id
              : null,
          senderNickname: peers != null && peers.isNotEmpty
              ? peers[(i ~/ 2) % peers.length].nickname
              : null,
          senderAvatar: peers != null && peers.isNotEmpty
              ? peers[(i ~/ 2) % peers.length].avatar
              : null,
          createdAt: now.subtract(Duration(minutes: examples[i].$3)),
          seq: i + 1,
        ),
    ];
  }

  bool _isHighlighted(ChatMessage message) {
    final target = widget.highlightMessageId;
    if (target == null || target.isEmpty) return false;
    return message.id == target ||
        message.clientMsgId == target ||
        message.serverId == target;
  }

  Future<void> _revealHighlighted() async {
    // 按需列表中目标可能尚未构建，先逐页查找，再定位到可见位置。
    while (mounted &&
        !_controller.messages.any(_isHighlighted) &&
        _canLoadHistory &&
        _historyError == null) {
      await _loadHistory();
    }
    for (var i = 0; mounted && _scroll.hasClients && i < 300; i++) {
      final target = _highlightKey.currentContext;
      if (target != null) {
        if (!target.mounted) return;
        await Scrollable.ensureVisible(target, alignment: 0.4);
        return;
      }
      if (!_controller.messages.any(_isHighlighted)) return;
      final position = _scroll.position;
      final next = (position.pixels + position.viewportDimension * 0.8).clamp(
        0.0,
        position.maxScrollExtent,
      );
      if (next <= position.pixels) return;
      _scroll.jumpTo(next);
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  void _indexMessages() {
    _messageById.clear();
    int? oldest;
    for (final message in _controller.messages) {
      _messageById[message.id] = message;
      final seq = message.seq;
      if (seq != null && seq > 0 && (oldest == null || seq < oldest)) {
        oldest = seq;
      }
    }
    _oldestSequence = oldest;
  }

  bool get _canLoadHistory =>
      widget.loadOlder != null &&
      _historyAvailable &&
      (_oldestSequence ?? 0) > 1;

  void _onScroll() {
    _scheduleRead();
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final showJump = position.pixels > 160;
    if (showJump != _showJump && mounted) {
      setState(() => _showJump = showJump);
    }
    if (position.maxScrollExtent > 0 &&
        position.extentAfter < 160 &&
        _canLoadHistory &&
        !_loadingHistory &&
        _historyError == null) {
      unawaited(_loadHistory());
    }
  }

  void _onActivity() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _scheduleRead();
  }

  void _scheduleRead() {
    if (_readScheduled) return;
    _readScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _readScheduled = false;
      if (!mounted ||
          !_foreground ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final viewport = _viewportKey.currentContext?.findRenderObject();
      if (viewport is! RenderBox || !viewport.hasSize) return;
      final bounds = viewport.localToGlobal(Offset.zero) & viewport.size;
      var seq = 0;
      for (final entry in _visibleKeys.entries) {
        final message = _messageById[entry.key];
        if (message == null || message.isMine || message.seq == null) continue;
        final box = entry.value.currentContext?.findRenderObject();
        if (box is RenderBox &&
            box.hasSize &&
            bounds.overlaps(box.localToGlobal(Offset.zero) & box.size) &&
            message.seq! > seq) {
          seq = message.seq!;
        }
      }
      if (seq > 0) {
        unawaited(
          _activity.reportRead(widget.convId, seq).catchError((Object _) {}),
        );
      }
    });
  }

  void _stopTyping() {
    _typingTimer?.cancel();
    if (_typing) {
      unawaited(
        _activity.transport
            .sendTyping(widget.convId, false)
            .catchError((Object _) {}),
      );
    }
    _typing = false;
    _lastTyping = null;
  }

  void _inputChanged(String value) {
    final canSend = value.trim().isNotEmpty;
    if (canSend != _canSend) setState(() => _canSend = canSend);
    if (!canSend) {
      _stopTyping();
      return;
    }
    final now = DateTime.now();
    if (!_typing ||
        _lastTyping == null ||
        now.difference(_lastTyping!) >= const Duration(seconds: 2)) {
      unawaited(
        _activity.transport
            .sendTyping(widget.convId, true)
            .catchError((Object _) {}),
      );
      _lastTyping = now;
    }
    _typing = true;
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 3), _stopTyping);
  }

  Future<void> _loadHistory() async {
    final loader = widget.loadOlder;
    final cursor = _oldestSequence;
    if (!mounted ||
        _loadingHistory ||
        !_canLoadHistory ||
        loader == null ||
        cursor == null) {
      return;
    }
    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });
    try {
      final page = await loader(cursor);
      if (!mounted) return;
      final added = _controller.prependHistory(page.messages);
      setState(() => _historyAvailable = page.hasMore && added > 0);
    } catch (_) {
      if (mounted) setState(() => _historyError = '历史消息加载失败');
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  void _showSendSuccess() {
    if (!mounted ||
        !widget.enableSendAnimation ||
        MediaQuery.maybeOf(context)?.disableAnimations == true) {
      return;
    }
    _pulseTimer?.cancel();
    setState(() {
      _sendPulse++;
      _pulseVisible = true;
    });
    _pulseTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _pulseVisible = false);
    });
  }

  void _onMessagesChanged() {
    _indexMessages();
    _scheduleRead();
    final count = _controller.messages.length;
    final added = count > _lastCount;
    _lastCount = count;
    setState(() {});
    if (added &&
        !_loadingHistory &&
        (_sendingFromInput || !_scroll.hasClients || _scroll.offset < 80)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      });
    }
  }

  void _send() {
    _sendingFromInput = true;
    final accepted = _controller.send(_input.text);
    _sendingFromInput = false;
    if (!accepted) return;
    _stopTyping();
    _input.clear();
    setState(() {
      _canSend = false;
      _simulationNotice = null;
    });
  }

  bool _startsGroup(List<ChatMessage> messages, int index) {
    if (index == 0) return true;
    final previous = messages[index - 1].createdAt.toLocal();
    final current = messages[index].createdAt.toLocal();
    return previous.year != current.year ||
        previous.month != current.month ||
        previous.day != current.day ||
        previous.hour != current.hour ||
        previous.minute != current.minute;
  }

  void _simulate(String action) {
    final transport = _controller.transport;
    if (transport is! MockChatTransport) return;
    if (action == 'typing' ||
        action == 'online' ||
        action == 'offline' ||
        action == 'read') {
      final group = _groupController?.group;
      final member = group?.members
          .where((m) => m.id != group.currentUserId)
          .firstOrNull;
      final userId = member?.id ?? widget.peerUserId;
      if (action == 'typing') {
        _activity.handleFrame('typing', {
          'convId': widget.convId,
          'userId': userId,
          'nickname': member?.nickname ?? widget.peerNickname,
          'typing': true,
        });
      } else if (action == 'read') {
        final seq = _controller.messages
            .where((m) => m.isMine && m.seq != null)
            .map((m) => m.seq!)
            .fold<int>(0, (a, b) => a > b ? a : b);
        _activity.handleFrame('msg.read', {
          'convId': widget.convId,
          'userId': userId,
          'seq': seq,
        });
      } else {
        _activity.handleFrame('presence', {
          'userId': userId,
          'online': action == 'online',
        });
      }
      return;
    }
    if (action == 'inbox') {
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const InboxDemoPage()));
      return;
    }
    if (action == 'other') {
      widget.onSimulateOther?.call();
      return;
    }
    if (action == 'group') {
      final demo = createDemoGroup();
      Navigator.of(context).push(
        MaterialPageRoute<String>(
          builder: (_) => ChatPage(
            convId: demo.group.id,
            group: demo.group,
            groupRepository: demo.repository,
          ),
        ),
      );
      return;
    }
    if (action == 'stress') {
      _simulateStressPage();
      return;
    }
    String? notice;
    switch (action) {
      case 'disconnect':
        transport.connection.simulateDisconnect();
        notice = '已模拟断线';
      case 'restore':
        transport.connection.restore();
        notice = '已模拟恢复';
      case 'fail':
        transport.failNextSend();
        notice = '下一次发送将模拟失败';
      case 'receive':
        if (transport.connection.isConnected) {
          if (widget.onSimulateIncoming != null) {
            widget.onSimulateIncoming!();
            notice = '已模拟收到消息';
            break;
          }
          final group = _groupController?.group;
          final peers = group?.members
              .where((m) => m.id != group.currentUserId)
              .toList();
          final sender = peers != null && peers.isNotEmpty
              ? peers[_simulatedSender++ % peers.length]
              : null;
          transport.simulateIncoming(
            senderId: sender?.id,
            senderNickname: sender?.nickname,
            senderAvatar: sender?.avatar,
          );
          notice = '已模拟收到消息';
        } else {
          notice = '请先恢复模拟连接';
        }
      case 'ack':
        notice = transport.repeatLastAck() ? '已模拟重复确认' : '请先成功发送一条消息';
    }
    setState(() => _simulationNotice = notice);
  }

  void _simulateStressPage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(
          convId: 'stress-demo',
          peerNickname: '千条消息演示',
          initialMessages: createChatStressMessages(),
        ),
      ),
    );
  }

  Future<void> _openGroupDetails() async {
    final controller = _groupController;
    if (controller == null) return;
    final left = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => GroupDetailPage(controller: controller),
      ),
    );
    if (!mounted || left != true) return;
    widget.onLeftGroup?.call(controller.group.id);
    if (mounted) Navigator.of(context).pop(controller.group.id);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTyping();
    _activity.removeListener(_onActivity);
    if (widget.activity == null) {
      _activity.dispose();
    } else {
      final activity = _activity;
      final convId = widget.convId;
      scheduleMicrotask(() => activity.typing.clearConversation(convId));
    }
    _pulseTimer?.cancel();
    _scroll.removeListener(_onScroll);
    unawaited(_inboxSubscription?.cancel());
    _controller.removeListener(_onMessagesChanged);
    _controller.dispose();
    _groupController?.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Widget _buildMessageItem(List<ChatMessage> messages, int index) {
    final message = messages[index];
    final highlighted = _isHighlighted(message);
    final bubble = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_startsGroup(messages, index))
          TimeDivider(time: message.createdAt, now: DateTime.now()),
        if (_groupController != null)
          GroupMessageBubble(
            key: ValueKey(message.id),
            message: message,
            onRetry: () => _controller.retry(message.id),
          )
        else
          MessageBubble(
            key: ValueKey(message.id),
            message: message,
            onRetry: () => _controller.retry(message.id),
            showReceipt: true,
            isRead:
                message.seq != null &&
                message.seq! <=
                    _activity.reads.readSeq(widget.convId, widget.peerUserId),
          ),
      ],
    );
    if (!highlighted) return bubble;
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: _highlightKey,
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.12),
        border: Border(left: BorderSide(color: colors.primary, width: 3)),
      ),
      child: bubble,
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.messages;
    _scheduleRead();
    final typingNames = _activity.typing
        .users(widget.convId)
        .map((id) => _activity.name(widget.convId, id))
        .toList();
    final presence = _activity.presence.status(widget.peerUserId);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: GestureDetector(
          onTap: _groupController == null ? null : _openGroupDetails,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_groupController?.group.name ?? widget.peerNickname),
              if (_groupController == null)
                Text(switch (presence) {
                  PresenceStatus.online => '在线',
                  PresenceStatus.offline => '离线',
                  PresenceStatus.unknown => '状态未知',
                }, style: Theme.of(context).textTheme.labelSmall),
              if (_simulationNotice != null)
                Text(
                  _simulationNotice!,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
            ],
          ),
        ),
        actions: [
          if (kDebugMode && widget.wsClient != null)
            IconButton(
              tooltip: '千条消息演示',
              icon: const Icon(Icons.speed),
              onPressed: () => _simulateStressPage(),
            ),
          if (widget.onSearch != null)
            IconButton(
              tooltip: '搜索聊天记录',
              onPressed: widget.onSearch,
              icon: const Icon(Icons.search_rounded),
            ),
          if (_groupController != null)
            IconButton(
              tooltip: '群详情',
              onPressed: _openGroupDetails,
              icon: const Icon(Icons.info_outline),
            ),
          if (_controller.transport is MockChatTransport)
            PopupMenuButton<String>(
              tooltip: '模拟消息操作',
              onSelected: _simulate,
              itemBuilder: (_) => [
                if (widget.inbox == null)
                  const PopupMenuItem(value: 'inbox', child: Text('打开未读与通知演示')),
                if (widget.onSimulateOther != null)
                  const PopupMenuItem(
                    value: 'other',
                    child: Text('模拟学习群收到 3 条'),
                  ),
                if (widget.inbox == null)
                  const PopupMenuItem(value: 'group', child: Text('打开模拟群聊')),
                if (widget.initialMessages == null)
                  const PopupMenuItem(value: 'stress', child: Text('千条消息演示')),
                const PopupMenuItem(
                  value: 'disconnect',
                  child: Text('模拟断线并自动恢复'),
                ),
                const PopupMenuItem(value: 'restore', child: Text('立即模拟恢复')),
                const PopupMenuItem(value: 'fail', child: Text('模拟下一次发送失败')),
                const PopupMenuItem(value: 'receive', child: Text('模拟收到对方消息')),
                const PopupMenuItem(value: 'ack', child: Text('模拟重复确认')),
                const PopupMenuItem(value: 'typing', child: Text('模拟对方输入')),
                const PopupMenuItem(value: 'online', child: Text('模拟好友上线')),
                const PopupMenuItem(value: 'offline', child: Text('模拟好友离线')),
                if (_groupController == null)
                  const PopupMenuItem(value: 'read', child: Text('模拟对方已读')),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          TypingIndicator(names: typingNames),
          if (widget.wsClient case final wsClient?)
            ListenableBuilder(
              listenable: wsClient,
              builder: (context, _) =>
                  WsConnectionBanner(state: wsClient.state),
            ),
          if (_controller.transport case final MockChatTransport transport)
            AnimatedBuilder(
              animation: transport.connection,
              builder: (context, _) =>
                  MockConnectionBanner(status: transport.connection.status),
            ),
          Expanded(
            child: Stack(
              key: _viewportKey,
              children: [
                if (messages.isEmpty)
                  const Center(child: Text('暂无消息，发一条试试吧'))
                else
                  ListView.builder(
                    controller: _scroll,
                    reverse: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: messages.length + (_canLoadHistory ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == messages.length) {
                        if (_loadingHistory) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }
                        return Center(
                          child: TextButton(
                            onPressed: _loadHistory,
                            child: Text(
                              _historyError == null
                                  ? '加载更早消息'
                                  : '历史消息加载失败 · 重试',
                            ),
                          ),
                        );
                      }
                      final message = messages[messages.length - 1 - index];
                      return KeyedSubtree(
                        key: _visibleKeys.putIfAbsent(
                          message.id,
                          GlobalKey.new,
                        ),
                        child: _buildMessageItem(
                          messages,
                          messages.length - 1 - index,
                        ),
                      );
                    },
                  ),
                if (_showJump)
                  Positioned(
                    right: 16,
                    bottom: 12,
                    child: FloatingActionButton.small(
                      heroTag: null,
                      tooltip: '回到最新消息',
                      onPressed: () => _scroll.animateTo(
                        0,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                      ),
                      child: const Icon(Icons.keyboard_arrow_down),
                    ),
                  ),
                if (_sendPulse > 0)
                  Positioned(
                    right: 16,
                    bottom: 48,
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: _pulseVisible ? 1 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: SonlRiveView(
                          asset: 'assets/rive/send_delight.riv',
                          stateMachine: 'SendSM',
                          inputName: 'burst',
                          trigger: _sendPulse,
                          width: 64,
                          height: 64,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ChatInputBar(
            controller: _input,
            canSend: _canSend,
            onChanged: _inputChanged,
            onSend: _send,
          ),
        ],
      ),
    );
  }
}
