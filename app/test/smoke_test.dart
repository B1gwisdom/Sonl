import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonl/app.dart';
import 'package:sonl/core/network/error_mapper.dart';
import 'package:sonl/core/providers.dart';
import 'package:sonl/core/storage/token_store.dart';
import 'package:sonl/core/ws/ws_client.dart';
import 'package:sonl/data/models/user.dart';
import 'package:sonl/data/repositories/auth_repository.dart';
import 'package:sonl/data/repositories/conversation_repository.dart';
import 'package:sonl/data/repositories/friend_repository.dart';
import 'package:sonl/data/models/conversation.dart';
import 'package:sonl/data/models/friend_request.dart';
import 'package:sonl/data/models/message.dart';
import 'package:sonl/data/repositories/user_repository.dart';

const _user = User(
  id: 'usr_1',
  username: 'demo1',
  nickname: '云朵一号',
  createdAt: 1,
);

/// 测试中不建立真实网络连接，保持顶栏状态为离线。
class _NoopWsClient extends WsClient {
  _NoopWsClient()
    : super(wsUrl: 'ws://localhost/ws', tokenProvider: () async => null);

  @override
  Future<void> connect() async {}

  @override
  void disconnect() {}
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({this.error});

  final ApiException? error;
  int loginCalls = 0;

  @override
  Future<AuthSession> login({
    required String username,
    required String password,
  }) async {
    loginCalls++;
    if (error != null) throw error!;
    return const AuthSession(token: 'token-1', user: _user);
  }

  @override
  Future<AuthSession> register({
    required String username,
    required String password,
    required String nickname,
  }) async {
    return const AuthSession(token: 'token-2', user: _user);
  }
}

class _FakeUserRepository implements UserRepository {
  @override
  Future<User> getMe() async => _user;

  @override
  Future<User> updateMe({String? nickname, String? avatar, String? bio}) async =>
      _user;

  @override
  Future<List<UserSearchItem>> searchUsers(String query) async => const [];
}

class _FakeConversationRepository implements ConversationRepository {
  @override
  Future<List<Conversation>> listConversations() async => const [];

  @override
  Future<List<Conversation>> listGroups() async => const [];

  @override
  Future<Conversation> createSingleConversation(String peerId) async =>
      throw UnimplementedError();

  @override
  Future<Conversation> createGroupConversation({
    required String name,
    required List<String> memberIds,
  }) async => throw UnimplementedError();

  @override
  Future<List<Message>> listMessages(
    String convId, {
    int? beforeSeq,
    int? afterSeq,
    int limit = 30,
  }) async => const [];

  @override
  Future<Conversation> addMembers(String convId, List<String> userIds) async =>
      throw UnimplementedError();

  @override
  Future<void> removeMember(String convId, String userId) async {}

  @override
  Future<void> markRead(String convId, int seq) async {}
}

class _FakeFriendRepository implements FriendRepository {
  @override
  Future<List<User>> listFriends() async => const [];

  @override
  Future<FriendRequestList> listRequests() async =>
      const FriendRequestList(incoming: [], outgoing: []);

  @override
  Future<FriendRequest> sendRequest(String toUserId, {String? message}) async =>
      throw UnimplementedError();

  @override
  Future<AcceptFriendResult> acceptRequest(String requestId) async =>
      throw UnimplementedError();

  @override
  Future<void> rejectRequest(String requestId) async {}

  @override
  Future<void> deleteFriend(String userId) async {}
}

Widget _app({
  TokenStore? tokenStore,
  AuthRepository? authRepository,
}) {
  return ProviderScope(
    overrides: [
      tokenStoreProvider.overrideWithValue(tokenStore ?? InMemoryTokenStore()),
      authRepositoryProvider.overrideWithValue(
        authRepository ?? _FakeAuthRepository(),
      ),
      userRepositoryProvider.overrideWithValue(_FakeUserRepository()),
      conversationRepositoryProvider.overrideWithValue(
        _FakeConversationRepository(),
      ),
      friendRepositoryProvider.overrideWithValue(_FakeFriendRepository()),
      wsClientProvider.overrideWithValue(_NoopWsClient()),
    ],
    child: const SonlApp(),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('未登录启动进入登录页', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Sonl'), findsOneWidget);
    expect(find.byKey(const ValueKey('login-username')), findsOneWidget);
    expect(find.byKey(const ValueKey('login-password')), findsOneWidget);
  });

  testWidgets('错误口令在表单内提示', (tester) async {
    await tester.pumpWidget(
      _app(
        authRepository: _FakeAuthRepository(
          error: const ApiException(
            code: 'AUTH_BAD_CREDENTIAL',
            message: '账号或口令错误',
            statusCode: 401,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('login-username')),
      'demo1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'wrongpwd',
    );
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('login-error')), findsOneWidget);
    expect(find.text('账号或口令错误'), findsOneWidget);
  });

  testWidgets('登录成功进入首页', (tester) async {
    final auth = _FakeAuthRepository();
    await tester.pumpWidget(_app(authRepository: auth));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('login-username')),
      'demo1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      '123456',
    );
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();

    expect(auth.loginCalls, 1);
    expect(find.byKey(const ValueKey('login-submit')), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('还没有会话'), findsOneWidget);
  });

  testWidgets('退出登录后回到登录页且无法回退进首页', (tester) async {
    await tester.pumpWidget(_app(tokenStore: InMemoryTokenStore('saved')));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.byTooltip('退出登录'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login-submit')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('已有持久化 Token 时自动登录', (tester) async {
    await tester.pumpWidget(
      _app(tokenStore: InMemoryTokenStore('saved-token')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('login-submit')), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
