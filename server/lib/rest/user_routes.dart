import 'package:shelf/shelf.dart';

import '../http/api_response.dart';
import '../http/request_utils.dart';
import '../middleware/auth_middleware.dart';
import '../services/auth_service.dart';

/// 当前用户资料 REST 路由（需先通过 requireAuth）。
class UserRoutes {
  UserRoutes(this.authService);

  final AuthService authService;

  Response getMe(Request request) {
    final user = authService.getUserById(currentUserId(request));
    if (user == null) {
      throw StateError('已认证用户不存在');
    }
    return jsonOk(user.toJson());
  }

  Future<Response> updateMe(Request request) async {
    final body = await readJsonMap(request);
    final user = authService.updateProfile(currentUserId(request), body);
    return jsonOk(user.toJson());
  }
}
