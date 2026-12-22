import 'package:flutter/material.dart';
import 'chat_controller.dart';
import 'chat_message.dart';
import 'chat_transport.dart';
import 'mock_chat_transport.dart';
import 'widgets/chat_input_bar.dart';
import 'widgets/message_bubble.dart';
import 'widgets/time_divider.dart';

/// 单聊页面。演示时使用内存传输，集成时可传入其他实现。
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.convId,
    this.peerNickname = '云朵二号',
    this.createTransport,
  });

  final String convId;
  final String peerNickname;
  final ChatTransport Function()? createTransport;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final ChatController _controller;
  int _lastCount = 0;
  bool _canSend = false;
  String? _simulationNotice;

  @override
  void initState() {
    super.initState();
    final transport = widget.createTransport?.call() ?? MockChatTransport();
    _controller = ChatController(
      convId: widget.convId,
      transport: transport,
      initialMessages: transport is MockChatTransport ? _examples() : null,
    );
    _lastCount = _controller.messages.length;
    _controller.addListener(_onMessagesChanged);
  }

  List<ChatMessage> _examples() {
    final now = DateTime.now();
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
          createdAt: now.subtract(Duration(minutes: examples[i].$3)),
        ),
    ];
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
    String? notice;
    switch (action) {
      case 'fail':
        transport.failNextSend();
        notice = '下一次发送将模拟失败';
      case 'receive':
        transport.simulateIncoming();
        notice = '已模拟收到消息';
      case 'ack':
        notice = transport.repeatLastAck() ? '已模拟重复确认' : '请先成功发送一条消息';
    }
    setState(() => _simulationNotice = notice);
  }

  @override
  void dispose() {
    _controller.removeListener(_onMessagesChanged);
    _controller.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.messages;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.peerNickname),
            if (_simulationNotice != null)
              Text(_simulationNotice!,
                  style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
        actions: [
          if (_controller.transport is MockChatTransport)
            PopupMenuButton<String>(
              tooltip: '模拟消息操作',
              onSelected: _simulate,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'fail', child: Text('模拟下一次发送失败')),
                PopupMenuItem(value: 'receive', child: Text('模拟收到对方消息')),
                PopupMenuItem(value: 'ack', child: Text('模拟重复确认')),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              reverse: true,
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final chronologicalIndex = messages.length - 1 - index;
                final message = messages[chronologicalIndex];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_startsGroup(messages, chronologicalIndex))
                      TimeDivider(time: message.createdAt, now: DateTime.now()),
                    MessageBubble(
                      key: ValueKey(message.id),
                      message: message,
                      onRetry: () => _controller.retry(message.id),
                    ),
                  ],
                );
              },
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
