import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/sqlite3.dart';

import 'config.dart';
import 'http/api_response.dart';
import 'middleware/auth_middleware.dart';
import 'middleware/error_middleware.dart';
import 'rest/auth_routes.dart';
import 'rest/user_routes.dart';
import 'services/auth_service.dart';

/// 服务端装配根：创建服务、注册 REST / WS 路由与全局中间件。
class SonlApp {
  SonlApp({required this.config, required this.db});

  final ServerConfig config;
  final Database db;

  late final Handler handler = _buildHandler();

  Handler _buildHandler() {
    final authService = AuthService(db: db, config: config);
    final authRoutes = AuthRoutes(authService);
    final userRoutes = UserRoutes(authService);
    final protected = Pipeline().addMiddleware(requireAuth(authService));

    final router = Router()
      ..get('/api/health', _health)
      ..post('/api/auth/register', authRoutes.register)
      ..post('/api/auth/login', authRoutes.login)
      ..get('/api/me', protected.addHandler(userRoutes.getMe))
      ..patch('/api/me', protected.addHandler(userRoutes.updateMe))
      ..all('/<ignored|.*>', _notFound);

    return const Pipeline()
        .addMiddleware(errorMiddleware())
        .addHandler(router.call);
  }

  Response _health(Request request) {
    return jsonOk({
      'status': 'ok',
      'time': DateTime.now().millisecondsSinceEpoch,
      'version': config.version,
    });
  }

  Response _notFound(Request request) {
    return jsonError('NOT_FOUND', '接口不存在', status: 404);
  }
}
