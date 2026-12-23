import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/error_mapper.dart';
import '../../core/providers.dart';
import '../../data/models/user.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  const AuthState({this.status = AuthStatus.unknown, this.user});

  final AuthStatus status;
  final User? user;

  bool get isAuthenticated => status == AuthStatus.authenticated;
}

/// 全局登录态：启动恢复、登录、注册、退出以及 Token 失效处理。
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    ref.watch(apiClientProvider).onAuthInvalid = _handleAuthInvalid;
    return const AuthState();
  }

  Future<void> _handleAuthInvalid() async {
    ref.read(wsClientProvider).disconnect();
    ref.read(chatInboxProvider).reset();
    if (state.status == AuthStatus.authenticated) {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  /// 启动时读取持久化 Token 并用 /api/me 校验。
  Future<void> bootstrap() async {
    final store = ref.read(tokenStoreProvider);
    try {
      await store.load();
    } catch (_) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    final token = store.token;
    if (token == null || token.isEmpty) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    try {
      final user = await ref.read(userRepositoryProvider).getMe();
      state = AuthState(status: AuthStatus.authenticated, user: user);
      unawaited(ref.read(wsClientProvider).connect());
    } on ApiException catch (error) {
      if (error.isAuthInvalid) {
        state = const AuthState(status: AuthStatus.unauthenticated);
      } else {
        // 网络不可用时仍停留在未登录态，允许用户重新登录。
        state = const AuthState(status: AuthStatus.unauthenticated);
      }
    } catch (_) {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> login(String username, String password) async {
    final session = await ref
        .read(authRepositoryProvider)
        .login(username: username.trim(), password: password);
    await ref.read(tokenStoreProvider).save(session.token);
    state = AuthState(status: AuthStatus.authenticated, user: session.user);
    unawaited(ref.read(wsClientProvider).connect());
  }

  Future<void> register({
    required String username,
    required String password,
    required String nickname,
  }) async {
    final session = await ref
        .read(authRepositoryProvider)
        .register(
          username: username.trim(),
          password: password,
          nickname: nickname.trim(),
        );
    await ref.read(tokenStoreProvider).save(session.token);
    state = AuthState(status: AuthStatus.authenticated, user: session.user);
    unawaited(ref.read(wsClientProvider).connect());
  }

  Future<void> logout() async {
    ref.read(wsClientProvider).disconnect();
    ref.read(chatInboxProvider).reset();
    await ref.read(tokenStoreProvider).clear();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
