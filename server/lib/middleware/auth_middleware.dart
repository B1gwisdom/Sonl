import 'package:shelf/shelf.dart';

import '../http/api_exception.dart';
import '../services/auth_service.dart';

/// 请求上下文里保存当前用户 ID 的键。
const String kUserIdContextKey = 'sonl.userId';

/// 校验 `Authorization: Bearer <token>`，成功后把 `userId` 写入请求上下文。
Middleware requireAuth(AuthService authService) {
  return (Handler innerHandler) {
    return (Request request) async {
      final header = request.headers['authorization'];
      if (header == null || !header.toLowerCase().startsWith('bearer ')) {
        throw ApiException.authInvalid('请先登录');
      }
      final token = header.substring(7).trim();
      final user = authService.authenticate(token);
      return innerHandler(
        request
            .change(context: {...request.context, kUserIdContextKey: user.id}),
      );
    };
  };
}

/// 从已通过 [requireAuth] 的请求上下文取当前用户 ID。
String currentUserId(Request request) {
  final userId = request.context[kUserIdContextKey];
  if (userId is! String) {
    throw ApiException.authInvalid();
  }
  return userId;
}
