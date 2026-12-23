import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/auth/login_page.dart';
import '../../features/auth/register_page.dart';
import '../../features/chat/chat_route_page.dart';
import '../../features/contacts/add_friend_page.dart';
import '../../features/contacts/friend_requests_page.dart';
import '../../features/groups/create_group_page.dart';
import '../../features/home/home_shell.dart';
import '../../features/search/search_page.dart';
import '../../features/splash/splash_page.dart';

/// 路由表与鉴权重定向：未登录访问深链统一跳转登录页。
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.onDispose(refresh.dispose);
  ref.listen<AuthState>(authControllerProvider, (_, _) => refresh.value++);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final location = state.matchedLocation;
      final isAuthRoute = location == '/login' || location == '/register';
      if (auth.status == AuthStatus.unknown) {
        return location == '/splash' ? null : '/splash';
      }
      if (auth.status == AuthStatus.unauthenticated) {
        return isAuthRoute ? null : '/login';
      }
      if (location == '/splash' || isAuthRoute) return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterPage()),
      GoRoute(path: '/home', builder: (_, _) => const HomeShell()),
      GoRoute(
        path: '/contacts',
        builder: (_, _) => const HomeShell(initialIndex: 1),
      ),
      GoRoute(
        path: '/contacts/add',
        builder: (_, _) => const AddFriendPage(),
      ),
      GoRoute(
        path: '/contacts/requests',
        builder: (_, _) => const FriendRequestsPage(),
      ),
      GoRoute(
        path: '/groups',
        builder: (_, _) => const HomeShell(initialIndex: 2),
      ),
      GoRoute(
        path: '/groups/create',
        builder: (_, _) => const CreateGroupPage(),
      ),
      GoRoute(
        path: '/search',
        builder: (_, state) => SearchPage(
          initialQuery: state.uri.queryParameters['q'] ?? '',
          convId: state.uri.queryParameters['convId'],
        ),
      ),
      GoRoute(
        path: '/chat/:convId',
        builder: (context, state) {
          final convId = state.pathParameters['convId'] ?? '';
          final name = state.uri.queryParameters['name'];
          final msgId = state.uri.queryParameters['msgId'];
          return ChatRoutePage(
            convId: convId,
            initialName: name,
            initialMessageId: msgId,
          );
        },
      ),
    ],
  );
});
