import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/ws/ws_client.dart';
import 'chat_controller.dart';
import 'chat_message.dart';
import 'chat_transport.dart';
import 'group_controller.dart';
import 'group_detail_page.dart';
import 'group_member.dart';
import 'group_repository.dart';
import 'mock_chat_transport.dart';
import 'notifiers/chat_inbox.dart';
import 'inbox_demo_page.dart';
import 'widgets/chat_input_bar.dart';
import 'widgets/mock_connection_banner.dart';
import 'widgets/group_message_bubble.dart';
import 'widgets/message_bubble.dart';
import 'widgets/time_divider.dart';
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

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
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

  @override
  void initState() {
    super.initState();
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
      onAcked: widget.onAcked,
      onFailed: widget.onFailed,
      onReceived: widget.onReceived,
    );
    widget.onControllerReady?.call(_controller);
    _lastCount = _controller.messages.length;
    _controller.addListener(_onMessagesChanged);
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
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    final context = _highlightKey.currentContext;
    if (context == null) return;
    await Scrollable.ensureVisible(
      context,
      alignment: 0.4,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  void _onMessagesChanged() {
    final count = _controller.messages.length;
    final added = count > _lastCount;
    _lastCount = count;
    setState(() {});
    if (added) {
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
    if (!_controller.send(_input.text)) return;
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
          ),
      ],
    );
    if (!highlighted) return bubble;
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: _highlightKey,
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.12),
        border: Border(
          left: BorderSide(color: colors.primary, width: 3),
        ),
      ),
      child: bubble,
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.messages;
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
              if (_simulationNotice != null)
                Text(
                  _simulationNotice!,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
            ],
          ),
        ),
        actions: [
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
                const PopupMenuItem(
                  value: 'disconnect',
                  child: Text('模拟断线并自动恢复'),
                ),
                const PopupMenuItem(value: 'restore', child: Text('立即模拟恢复')),
                const PopupMenuItem(value: 'fail', child: Text('模拟下一次发送失败')),
                const PopupMenuItem(value: 'receive', child: Text('模拟收到对方消息')),
                const PopupMenuItem(value: 'ack', child: Text('模拟重复确认')),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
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
            child: messages.isEmpty
                ? const Center(child: Text('暂无消息，发一条试试吧'))
                : SingleChildScrollView(
                    controller: _scroll,
                    reverse: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = messages.length - 1; i >= 0; i--)
                          _buildMessageItem(messages, i),
                      ],
                    ),
                  ),
          ),
          ChatInputBar(
            controller: _input,
            canSend: _canSend,
            onChanged: (value) {
              final canSend = value.trim().isNotEmpty;
              if (canSend != _canSend) setState(() => _canSend = canSend);
            },
            onSend: _send,
          ),
        ],
      ),
    );
  }
}
