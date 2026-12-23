import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/ws/ws_client.dart';
import '../../core/ws/ws_frame.dart';
import '../../data/repositories/conversation_repository.dart';
import 'chat_activity.dart';

/// 应用级状态供聊天页和 B 的好友列表共同监听。
final chatActivityProvider = Provider<ChatActivity>((ref) {
  final client = ref.watch(wsClientProvider);
  final activity = ChatActivity(
    transport: _WsActivityTransport(
      client,
      ref.watch(conversationRepositoryProvider),
      typingSupported: const bool.fromEnvironment('SONL_TYPING_SUPPORTED'),
    ),
  );
  final sub = client.frames.listen((frame) {
    activity.handleFrame(frame.type, frame.data);
  });
  ref.onDispose(() {
    unawaited(sub.cancel());
    activity.dispose();
  });
  return activity;
});

class _WsActivityTransport implements ChatActivityTransport {
  _WsActivityTransport(
    this.client,
    this.repository, {
    this.typingSupported = false,
  });

  final WsClient client;
  final ConversationRepository repository;
  final bool typingSupported;

  @override
  Future<void> sendTyping(String convId, bool typing) async {
    // 当前服务端尚未处理 typing；上线该帧后再开启发送。
    if (!typingSupported) return;
    client.sendFrame(
      WsFrame(
        type: 'typing',
        id: client.nextRequestId(),
        data: {'convId': convId, 'typing': typing},
      ),
    );
  }

  @override
  Future<void> sendRead(String convId, int seq) =>
      repository.markRead(convId, seq);
}
