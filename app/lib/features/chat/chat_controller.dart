import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'chat_message.dart';
import 'chat_transport.dart';

/// 管理消息列表和发送状态，页面通过监听变化刷新。
class ChatController extends ChangeNotifier {
  ChatController({
    required this.convId,
    required this.transport,
    List<ChatMessage>? initialMessages,
    String Function()? createId,
  })  : _messages = List.of(initialMessages ?? const []),
        _createId = createId ?? _uuid {
    _subscription = transport.events.listen(_handleEvent);
  }

  final String convId;
  final ChatTransport transport;
  final List<ChatMessage> _messages;
  final String Function() _createId;
  late final StreamSubscription<ChatEvent> _subscription;
  bool _disposed = false;

  List<ChatMessage> get messages => List.unmodifiable(_messages);

  /// 应用级消息入口已分发到当前会话时调用。
  void receiveMessage(ChatMessage message) => _handleEvent(IncomingMessage(message));

  /// 返回是否接受了输入，接受后立即插入发送中的气泡。
  bool send(String input) {
    final content = input.trim();
    if (_disposed || content.isEmpty || content.length > 2000) return false;
    final id = _createId();
    final message = ChatMessage(
      id: id,
      clientMsgId: id,
      content: content,
      createdAt: DateTime.now(),
      isMine: true,
      status: MessageStatus.sending,
    );
    _messages.add(message);
    notifyListeners();
    unawaited(_deliver(message));
    return true;
  }

  void retry(String id) {
    if (_disposed) return;
    final index = _messages.indexWhere((m) => m.id == id);
    if (index < 0 || _messages[index].status != MessageStatus.failed) return;
    final message = _messages[index].copyWith(status: MessageStatus.sending);
    _messages[index] = message;
    notifyListeners();
    unawaited(_deliver(message));
  }

  Future<void> _deliver(ChatMessage message) async {
    try {
      final ack = await transport.send(convId, message);
      if (!_disposed) _applyAck(ack);
    } catch (_) {
      if (_disposed) return;
      final index = _messages.indexWhere((m) => m.id == message.id);
      if (index >= 0 && _messages[index].status == MessageStatus.sending) {
        _messages[index] =
            _messages[index].copyWith(status: MessageStatus.failed);
        notifyListeners();
      }
    }
  }

  void _applyAck(ChatAck ack) {
    final index = _messages.indexWhere(
      (m) => m.isMine && m.clientMsgId == ack.clientMsgId,
    );
    if (index < 0 || _messages[index].status == MessageStatus.sent) return;
    _messages[index] = _messages[index].copyWith(
      status: MessageStatus.sent,
      serverId: ack.messageId,
      seq: ack.seq,
      createdAt: ack.createdAt,
    );
    notifyListeners();
  }

  void _handleEvent(ChatEvent event) {
    if (_disposed) return;
    switch (event) {
      case RepeatedAck(:final ack):
        _applyAck(ack);
      case IncomingMessage(:final message):
        final exists = _messages.any((m) =>
            m.id == message.id ||
            (message.clientMsgId != null &&
                m.clientMsgId == message.clientMsgId) ||
            (message.serverId != null && m.serverId == message.serverId));
        if (!exists) {
          _messages.add(message);
          notifyListeners();
        }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    transport.dispose();
    super.dispose();
  }

  static final _random = Random();

  static String _uuid() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
