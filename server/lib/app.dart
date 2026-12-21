import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/sqlite3.dart';

import 'config.dart';
import 'http/api_response.dart';
import 'middleware/auth_middleware.dart';
import 'middleware/error_middleware.dart';
import 'rest/auth_routes.dart';
import 'rest/conversation_routes.dart';
import 'rest/user_routes.dart';
import 'services/auth_service.dart';
import 'services/conversation_service.dart';
import 'services/message_service.dart';
import 'ws/connection_registry.dart';
import 'ws/handlers/message_handler.dart';
import 'ws/ws_gateway.dart';

/// 服务端装配根：创建服务、注册 REST / WS 路由与全局中间件。
class SonlApp {
  SonlApp({
    required this.config,
    required this.db,
    this.wsOptions = const WsGatewayOptions(),
  }) {
    _buildHandler();
  }

  final ServerConfig config;
  final Database db;
  final WsGatewayOptions wsOptions;

  final ConnectionRegistry registry = ConnectionRegistry();
  late final ConversationService conversationService;
  late final MessageService messageService;
  late final MessageHandler messageHandler;
  late final WsGateway wsGateway;
  late final Handler handler;

  Handler _buildHandler() {
    final authService = AuthService(
      db: db,
      config: config,
      isOnline: registry.isOnline,
    );
    conversationService = ConversationService(db: db, authService: authService);
    messageService = MessageService(
      db: db,
      conversationService: conversationService,
    );
    messageHandler = MessageHandler(
      messageService: messageService,
      registry: registry,
    );
    wsGateway = WsGateway(
      db: db,
      authService: authService,
      registry: registry,
      options: wsOptions,
      messageHandler: messageHandler,
    );
    final authRoutes = AuthRoutes(authService);
    final userRoutes = UserRoutes(authService);
    final conversationRoutes = ConversationRoutes(
      conversationService: conversationService,
      messageService: messageService,
    );
    final protected = Pipeline().addMiddleware(requireAuth(authService));

    final router = Router()
      ..get('/api/health', _health)
      ..post('/api/auth/register', authRoutes.register)
      ..post('/api/auth/login', authRoutes.login)
      ..get('/api/me', protected.addHandler(userRoutes.getMe))
      ..patch('/api/me', protected.addHandler(userRoutes.updateMe))
      ..get('/api/conversations', protected.addHandler(conversationRoutes.list))
      ..get(
        '/api/conversations/<convId>/messages',
        protected.addHandler(conversationRoutes.listMessages),
      )
      ..get('/ws', wsGateway.handler)
      ..all('/<ignored|.*>', _notFound);

    handler = const Pipeline()
        .addMiddleware(errorMiddleware())
        .addHandler(router.call);
    return handler;
  }

  /// 停止 WS 网关的后台定时器并关闭在线连接（测试/进程退出时调用）。
  Future<void> dispose() => wsGateway.dispose();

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
