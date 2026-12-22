import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/sqlite3.dart';

import 'config.dart';
import 'http/api_response.dart';
import 'middleware/auth_middleware.dart';
import 'middleware/error_middleware.dart';
import 'rest/auth_routes.dart';
import 'rest/conversation_routes.dart';
import 'rest/friend_routes.dart';
import 'rest/group_routes.dart';
import 'rest/user_routes.dart';
import 'services/auth_service.dart';
import 'services/conversation_service.dart';
import 'services/friend_service.dart';
import 'services/group_service.dart';
import 'services/message_service.dart';
import 'ws/connection_registry.dart';
import 'ws/handlers/message_handler.dart';
import 'ws/handlers/read_handler.dart';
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
  late final FriendService friendService;
  late final GroupService groupService;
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
    friendService = FriendService(
      db: db,
      authService: authService,
      conversationService: conversationService,
      registry: registry,
    );
    groupService = GroupService(
      db: db,
      authService: authService,
      conversationService: conversationService,
      registry: registry,
    );
    messageService = MessageService(
      db: db,
      conversationService: conversationService,
    );
    messageHandler = MessageHandler(
      messageService: messageService,
      registry: registry,
    );
    final readHandler = ReadHandler(
      conversationService: conversationService,
      registry: registry,
    );
    wsGateway = WsGateway(
      db: db,
      authService: authService,
      registry: registry,
      options: wsOptions,
      messageHandler: messageHandler,
      readHandler: readHandler,
    );
    final authRoutes = AuthRoutes(authService);
    final userRoutes = UserRoutes(authService);
    final friendRoutes = FriendRoutes(friendService);
    final groupRoutes = GroupRoutes(groupService);
    final conversationRoutes = ConversationRoutes(
      conversationService: conversationService,
      messageService: messageService,
      registry: registry,
    );
    final protected = Pipeline().addMiddleware(requireAuth(authService));

    final router = Router()
      ..get('/api/health', _health)
      ..post('/api/auth/register', authRoutes.register)
      ..post('/api/auth/login', authRoutes.login)
      ..get('/api/me', protected.addHandler(userRoutes.getMe))
      ..patch('/api/me', protected.addHandler(userRoutes.updateMe))
      ..get('/api/users/search', protected.addHandler(friendRoutes.searchUsers))
      ..post(
        '/api/friends/requests',
        protected.addHandler(friendRoutes.sendRequest),
      )
      ..get(
        '/api/friends/requests',
        protected.addHandler(friendRoutes.listRequests),
      )
      ..post(
        '/api/friends/requests/<requestId>/accept',
        protected.addHandler(friendRoutes.accept),
      )
      ..post(
        '/api/friends/requests/<requestId>/reject',
        protected.addHandler(friendRoutes.reject),
      )
      ..get('/api/friends', protected.addHandler(friendRoutes.listFriends))
      ..delete(
        '/api/friends/<userId>',
        protected.addHandler(friendRoutes.deleteFriend),
      )
      ..get('/api/conversations', protected.addHandler(conversationRoutes.list))
      ..post(
        '/api/conversations',
        protected.addHandler(groupRoutes.createConversation),
      )
      ..get('/api/groups', protected.addHandler(groupRoutes.listGroups))
      ..get(
        '/api/conversations/<convId>/messages',
        protected.addHandler(conversationRoutes.listMessages),
      )
      ..post(
        '/api/conversations/<convId>/members',
        protected.addHandler(groupRoutes.addMembers),
      )
      ..delete(
        '/api/conversations/<convId>/members/<userId>',
        protected.addHandler(groupRoutes.removeMember),
      )
      ..post(
        '/api/conversations/<convId>/read',
        protected.addHandler(conversationRoutes.markRead),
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
