import 'dart:async';

import '../../core/ws/ws_client.dart';
import '../../core/ws/ws_frame.dart';
import '../../data/models/message.dart';
import 'chat_message.dart';
import 'chat_transport.dart';

/// 群聊/单聊发送者展示信息，由上层用会话成员解析。
class ChatSenderProfile {
  const ChatSenderProfile({this.nickname, this.avatar});

  final String? nickname;
  final String? avatar;
}

typedef ChatSenderResolver = ChatSenderProfile? Function(String senderId);

class _WsPending {
  const _WsPending({required this.requestId, required this.completer});

  final String requestId;
  final Completer<ChatAck> completer;
}

/// 基于 [WsClient] 的真实聊天传输：发送 msg.send、接收 msg.ack/msg.new、处理 err 与断线。
class WsChatTransport implements ChatTransport {
  WsChatTransport({
    required WsClient client,
    required this.convId,
    required this.currentUserId,
    ChatSenderResolver? resolveSender,
    this.ackTimeout = const Duration(seconds: 10),
  }) : _client = client,
       _resolveSender = resolveSender {
    _lastConnected = client.state.isConnected;
    _hasConnectedOnce = _lastConnected;
    client.addListener(_onClientChanged);
    _frameSub = client.frames.listen(_onFrame);
  }

  final WsClient _client;
  final String convId;
  final String currentUserId;
  final ChatSenderResolver? _resolveSender;
  final Duration ackTimeout;

  final _events = StreamController<ChatEvent>.broadcast(sync: true);
  final _reconnects = StreamController<void>.broadcast(sync: true);
  final _pending = <String, _WsPending>{};
  final _requests = <String, String>{};

  late final StreamSubscription<WsFrame> _frameSub;
  bool _lastConnected = false;
  bool _hasConnectedOnce = false;
  bool _disposed = false;
  int _lastSeq = 0;

  /// 当前会话已见到的最大 seq，用于重连后 afterSeq 补拉。
  int get lastSeq => _lastSeq;

  /// 断线后再次认证成功时触发，用于补拉离线消息。
  Stream<void> get reconnects => _reconnects.stream;

  @override
  Stream<ChatEvent> get events => _events.stream;

  void updateLastSeq(int seq) {
    if (seq > _lastSeq) _lastSeq = seq;
  }

  @override
  Future<ChatAck> send(String convId, ChatMessage message) async {
    if (_disposed) throw StateError('传输已关闭');
    if (convId != this.convId) throw StateError('会话不匹配');
    if (!_client.state.isConnected) throw StateError('连接未就绪');

    final clientMsgId = message.clientMsgId ?? message.id;
    final requestId = _client.nextRequestId();
    final completer = Completer<ChatAck>();
    _pending[clientMsgId] = _WsPending(
      requestId: requestId,
      completer: completer,
    );
    _requests[requestId] = clientMsgId;

    final sent = _client.sendFrame(
      WsFrame(
        type: 'msg.send',
        id: requestId,
        ts: DateTime.now().millisecondsSinceEpoch,
        data: <String, dynamic>{
          'clientMsgId': clientMsgId,
          'convId': convId,
          'type': 'text',
          'content': message.content,
        },
      ),
    );
    if (!sent) {
      _pending.remove(clientMsgId);
      _requests.remove(requestId);
      throw StateError('发送失败');
    }

    try {
      return await completer.future.timeout(ackTimeout);
    } on TimeoutException {
      _pending.remove(clientMsgId);
      _requests.remove(requestId);
      throw TimeoutException('发送超时');
    }
  }

  void _onClientChanged() {
    if (_disposed) return;
    final connected = _client.state.isConnected;
    if (connected && !_lastConnected) {
      if (_hasConnectedOnce) _reconnects.add(null);
      _hasConnectedOnce = true;
    } else if (!connected && _lastConnected) {
      _failAllPending(StateError('连接已断开'));
    }
    _lastConnected = connected;
  }

  void _onFrame(WsFrame frame) {
    if (_disposed) return;
    switch (frame.type) {
      case 'msg.ack':
        _handleAck(frame.data);
      case 'msg.new':
        _handleNew(frame.data);
      case 'err':
        _handleError(frame.data);
    }
  }

  void _handleAck(Map<String, dynamic> data) {
    final ack = _parseAck(data);
    if (ack == null) return;
    updateLastSeq(ack.seq);
    final pending = _pending.remove(ack.clientMsgId);
    if (pending == null) {
      _events.add(RepeatedAck(ack));
      return;
    }
    _requests.remove(pending.requestId);
    if (!pending.completer.isCompleted) pending.completer.complete(ack);
  }

  ChatAck? _parseAck(Map<String, dynamic> data) {
    final clientMsgId = data['clientMsgId'];
    final msgId = data['msgId'];
    final seq = data['seq'];
    final createdAt = data['createdAt'];
    final ackConvId = data['convId'];
    if (clientMsgId is! String || msgId is! String) return null;
    if (seq is! num || createdAt is! num) return null;
    if (ackConvId is String && ackConvId != convId) return null;
    return ChatAck(
      clientMsgId: clientMsgId,
      messageId: msgId,
      seq: seq.toInt(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdAt.toInt()),
    );
  }

  void _handleNew(Map<String, dynamic> data) {
    final raw = data['message'];
    if (raw is! Map<Object?, Object?>) return;
    final Message message;
    try {
      message = Message.fromJson(Map<String, dynamic>.from(raw));
    } catch (_) {
      return;
    }
    if (message.convId != convId) return;
    updateLastSeq(message.seq);
    final profile = _resolveSender?.call(message.senderId);
    _events.add(
      IncomingMessage(
        ChatMessage.fromProtocol(
          message,
          currentUserId: currentUserId,
          senderNickname: profile?.nickname,
          senderAvatar: profile?.avatar,
        ),
      ),
    );
  }

  void _handleError(Map<String, dynamic> data) {
    final refId = data['refId'];
    if (refId is! String) return;
    final clientMsgId = _requests.remove(refId);
    if (clientMsgId == null) return;
    final pending = _pending.remove(clientMsgId);
    if (pending == null || pending.completer.isCompleted) return;
    final code = data['code'];
    final rawMessage = data['message'];
    final message = rawMessage is String && rawMessage.isNotEmpty
        ? rawMessage
        : (code is String ? code : '发送失败');
    pending.completer.completeError(StateError(message));
  }

  void _failAllPending(Object error) {
    final pendingList = _pending.values.toList(growable: false);
    _pending.clear();
    _requests.clear();
    for (final pending in pendingList) {
      if (!pending.completer.isCompleted) {
        pending.completer.completeError(error);
      }
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_frameSub.cancel());
    _client.removeListener(_onClientChanged);
    _failAllPending(StateError('传输已关闭'));
    unawaited(_events.close());
    unawaited(_reconnects.close());
  }
}
