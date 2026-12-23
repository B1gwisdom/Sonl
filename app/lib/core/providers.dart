import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/auth_repository.dart';
import '../data/repositories/conversation_repository.dart';
import '../data/repositories/friend_repository.dart';
import '../data/repositories/local_message_repository.dart';
import '../data/repositories/user_repository.dart';
import 'config/env.dart';
import 'network/api_client.dart';
import 'storage/token_store.dart';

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
