import 'dart:async';

import '../../../core/ws/ws_client.dart';
import '../../../core/ws/ws_frame.dart';
import '../../../data/models/conversation.dart';
import '../../../data/models/message.dart';
import '../../../data/repositories/conversation_repository.dart';
import '../chat_message.dart';
import 'chat_inbox.dart';
import 'message_notice.dart';

/// 将全局 WS 的 `msg.new` 转换为应用级消息通知（未读、横幅、系统通知）。
class WsInboxBridge {
  WsInboxBridge({
    required WsClient client,
    required ChatInbox inbox,
    required ConversationRepository conversations,
    required String Function() currentUserId,
  }) : _client = client,
       _inbox = inbox,
       _conversations = conversations,
       _currentUserId = currentUserId {
    _frameSub = _client.frames.listen(_onFrame);
    _client.addListener(_onClientChanged);
    _wasConnected = _client.state.isConnected;
  }

  final WsClient _client;
  final ChatInbox _inbox;
  final ConversationRepository _conversations;
  final String Function() _currentUserId;

  late final StreamSubscription<WsFrame> _frameSub;
  bool _wasConnected = false;
  bool _disposed = false;
  String? _cachedUserId;
  final Map<String, Conversation> _cache = {};
  Future<void>? _refreshing;

  void _onClientChanged() {
    if (_disposed) return;
    final connected = _client.state.isConnected;
    if (connected && !_wasConnected) {
      unawaited(refreshConversations());
    }
    _wasConnected = connected;
  }

  Future<void> refreshConversations() {
    final inFlight = _refreshing;
    if (inFlight != null) return inFlight;
    final future = _doRefresh();
    _refreshing = future;
    return future.whenComplete(() {
      if (identical(_refreshing, future)) _refreshing = null;
    });
  }

  Future<void> _doRefresh() async {
    final uid = _currentUserId();
    if (uid.isEmpty) return;
    if (_cachedUserId != uid) {
      _cache.clear();
      _cachedUserId = uid;
    }
    try {
      final list = await _conversations.listConversations();
      if (_disposed) return;
      _cache
        ..clear()
        ..addEntries(list.map((c) => MapEntry(c.id, c)));
    } catch (_) {
      // 拉取会话元数据失败时仍按未知会话兜底展示通知。
    }
  }

  void _onFrame(WsFrame frame) {
    if (_disposed) return;
    if (frame.type == 'conversation.new') {
      final raw = frame.data['conversation'];
      if (raw is Map<Object?, Object?>) {
        try {
          final conversation = Conversation.fromJson(
            Map<String, dynamic>.from(raw),
          );
          if (conversation.id.isNotEmpty) _cache[conversation.id] = conversation;
        } catch (_) {
          unawaited(refreshConversations());
        }
      } else {
        unawaited(refreshConversations());
      }
      return;
    }
    if (frame.type != 'msg.new') return;
    final raw = frame.data['message'];
    if (raw is! Map<Object?, Object?>) return;
    final Message message;
    try {
      message = Message.fromJson(Map<String, dynamic>.from(raw));
    } catch (_) {
      return;
    }
    unawaited(_handleMessage(message));
  }

  Future<void> _handleMessage(Message message) async {
    final uid = _currentUserId();
    if (uid.isEmpty || message.senderId == uid) return;
    if (message.convId.isEmpty) return;
    if (_cachedUserId != uid) {
      _cache.clear();
      _cachedUserId = uid;
    }
    if (!_cache.containsKey(message.convId)) {
      await refreshConversations();
      if (_disposed) return;
    }
    final conversation = _cache[message.convId];
    final sender = _resolveSender(conversation, message.senderId);
    final senderName = sender?.displayName ?? '新消息';
    final chatMessage = ChatMessage.fromProtocol(
      message,
      currentUserId: uid,
      senderNickname: senderName,
      senderAvatar: sender?.avatar,
    );
    _inbox.receive(
      MessageNotice(
        convId: message.convId,
        conversationName: conversation?.title ?? message.convId,
        senderName: senderName,
        message: chatMessage,
        isGroup: conversation?.isGroup ?? false,
      ),
    );
  }

  SenderInfo? _resolveSender(Conversation? conversation, String senderId) {
    if (conversation == null) return null;
    for (final member in conversation.members) {
      if (member.id == senderId) {
        return SenderInfo(member.displayName, member.avatar);
      }
    }
    final peer = conversation.peer;
    if (peer != null && peer.id == senderId) {
      return SenderInfo(peer.displayName, peer.avatar);
    }
    return null;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_frameSub.cancel());
    _client.removeListener(_onClientChanged);
  }
}

class SenderInfo {
  const SenderInfo(this.displayName, this.avatar);

  final String displayName;
  final String? avatar;
}
