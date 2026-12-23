import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/auth_repository.dart';
import '../data/repositories/conversation_repository.dart';
import '../data/repositories/friend_repository.dart';
import '../data/repositories/local_message_repository.dart';
import '../data/repositories/user_repository.dart';
import '../features/auth/auth_controller.dart';
import '../features/chat/notifiers/chat_inbox.dart';
import '../features/chat/notifiers/ws_inbox_bridge.dart';
import 'config/env.dart';
import 'network/api_client.dart';
import 'notifications/android_notification_backend.dart';
import 'notifications/local_notifier.dart';
import 'storage/token_store.dart';
import 'ws/ws_client.dart';

/// 全局依赖注入：测试可在 ProviderScope 中 override 这些 Provider。
final tokenStoreProvider = Provider<TokenStore>(
  (ref) => SharedPreferencesTokenStore(),
);

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    tokenStore: ref.watch(tokenStoreProvider),
    baseUrl: Env.apiBase,
  );
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => ApiAuthRepository(ref.watch(apiClientProvider)),
);

final userRepositoryProvider = Provider<UserRepository>(
  (ref) => ApiUserRepository(ref.watch(apiClientProvider)),
);

final friendRepositoryProvider = Provider<FriendRepository>(
  (ref) => ApiFriendRepository(ref.watch(apiClientProvider)),
);

final conversationRepositoryProvider = Provider<ConversationRepository>(
  (ref) => ApiConversationRepository(ref.watch(apiClientProvider)),
);

final localMessageRepositoryProvider = Provider<LocalMessageRepository>(
  (ref) => LocalMessageRepository(),
);

/// 全局唯一 WS 客户端；登录后由 AuthController 触发连接，退出时断开。
final wsClientProvider = Provider<WsClient>((ref) {
  final client = WsClient(
    wsUrl: Env.wsBase,
    tokenProvider: () async => ref.read(tokenStoreProvider).token,
  );
  ref.onDispose(client.dispose);
  return client;
});

/// 供 UI 监听的连接状态流。
final wsConnectionProvider = StreamProvider<WsClientState>(
  (ref) => ref.watch(wsClientProvider).states,
);

/// 平台本地通知入口；非 Android 平台或不支持时自动降级为仅角标。
final localNotifierProvider = Provider<LocalNotifier>(
  (ref) => LocalNotifier(AndroidNotificationBackend()),
);

/// 应用级消息收件箱：未读计数、应用内横幅与本地通知。
final chatInboxProvider = Provider<ChatInbox>((ref) {
  final inbox = ChatInbox(localNotifier: ref.watch(localNotifierProvider));
  ref.onDispose(inbox.dispose);
  return inbox;
});

/// 全局 WS 消息桥：所有会话的 `msg.new` 进入收件箱。
final wsInboxBridgeProvider = Provider<WsInboxBridge>((ref) {
  final bridge = WsInboxBridge(
    client: ref.watch(wsClientProvider),
    inbox: ref.watch(chatInboxProvider),
    conversations: ref.watch(conversationRepositoryProvider),
    currentUserId: () => ref.read(authControllerProvider).user?.id ?? '',
  );
  ref.onDispose(bridge.dispose);
  return bridge;
});
