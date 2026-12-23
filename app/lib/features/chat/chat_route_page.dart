import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/error_mapper.dart';
import '../../core/providers.dart';
import '../../core/widgets/loading_view.dart';
import '../../core/ws/ws_client.dart';
import '../auth/auth_controller.dart';
import 'chat_controller.dart';
import 'chat_history_sync.dart';
import 'chat_message.dart';
import 'chat_page.dart';
import 'ws_chat_transport.dart';

/// 真实聊天路由页：加载历史、创建 WS 传输、断线重连后按 afterSeq 补拉。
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
  ChatController? _controller;
  StreamSubscription<void>? _reconnectSub;
  bool _loading = true;
  String? _error;
  String _currentUserId = '';
  String _title = '';
  List<ChatMessage> _initialMessages = const [];

  @override
  void initState() {
    super.initState();
    _wsClient = ref.read(wsClientProvider);
    _currentUserId = ref.read(authControllerProvider).user?.id ?? '';
    _title = widget.initialName ?? widget.convId;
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

  ChatSenderProfile? _resolveSender(String senderId) {
    if (senderId == _currentUserId) return null;
    return ChatSenderProfile(nickname: _title);
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final messages = await ref
          .read(conversationRepositoryProvider)
          .listMessages(widget.convId, limit: 30);
      if (!mounted) return;
      final converted = messages
          .map(
            (message) => ChatMessage.fromProtocol(
              message,
              currentUserId: _currentUserId,
              senderNickname: message.senderId == _currentUserId ? null : _title,
            ),
          )
          .toList(growable: false);
      if (messages.isNotEmpty) {
        _transport.updateLastSeq(
          messages.map((message) => message.seq).reduce(max),
        );
      }
      setState(() {
        _initialMessages = converted;
        _loading = false;
        _error = null;
      });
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

  Future<void> _pullAfterReconnect() async {
    if (_loading) return;
    try {
      final pulled = await _sync.pullAfter(_transport.lastSeq);
      if (!mounted || pulled.isEmpty) return;
      for (final message in pulled) {
        _transport.updateLastSeq(message.seq);
        _controller?.receiveMessage(
          ChatMessage.fromProtocol(
            message,
            currentUserId: _currentUserId,
            senderNickname: message.senderId == _currentUserId ? null : _title,
          ),
        );
      }
    } catch (_) {
      // 补拉失败不打断当前会话，等待下次重连再次触发。
    }
  }

  void _bindController(ChatController controller) {
    _controller = controller;
  }

  @override
  void dispose() {
    unawaited(_reconnectSub?.cancel());
    _transport.dispose();
    super.dispose();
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
      onControllerReady: _bindController,
    );
  }
}
