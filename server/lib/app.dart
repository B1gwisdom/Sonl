import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/sqlite3.dart';

import 'config.dart';
import 'http/api_response.dart';

/// 服务端装配根：创建数据库连接、注册 REST / WS 路由。
class SonlApp {
  SonlApp({required this.config, required this.db});

  final ServerConfig config;
  final Database db;

  late final Handler handler = _buildHandler();

  Handler _buildHandler() {
    final router = Router()
      ..get('/api/health', _health)
      ..all('/<ignored|.*>', _notFound);

    return const Pipeline().addHandler(router.call);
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
