import 'package:shelf/shelf.dart';

import '../http/api_response.dart';
import '../http/request_utils.dart';
import '../services/auth_service.dart';

/// 认证相关 REST 路由：注册、登录。
class AuthRoutes {
  AuthRoutes(this.authService);

  final AuthService authService;

  Future<Response> register(Request request) async {
    final body = await readJsonMap(request);
    final result = authService.register(
      username: body['username'],
      password: body['password'],
      nickname: body['nickname'],
    );
    return jsonOk(result.toJson());
  }

  Future<Response> login(Request request) async {
    final body = await readJsonMap(request);
    final result = authService.login(
      username: body['username'],
      password: body['password'],
    );
    return jsonOk(result.toJson());
  }
}
