import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../http/api_exception.dart';
import '../http/api_response.dart';
import '../middleware/auth_middleware.dart';
import '../services/conversation_service.dart';
import '../services/message_service.dart';

/// 会话与消息历史 REST 路由（需先通过 requireAuth，见 docs/protocol.md §3.5）。
class ConversationRoutes {
  ConversationRoutes({
    required this.conversationService,
    required this.messageService,
  });

  final ConversationService conversationService;
  final MessageService messageService;

  /// `GET /api/conversations`：当前用户全部会话，按 `lastMsgAt` 倒序。
  Response list(Request request) {
    final userId = currentUserId(request);
    final conversations = conversationService.listConversations(userId);
    return jsonOk(
      conversations.map((conversation) => conversation.toJson()).toList(),
    );
  }

  /// `GET /api/conversations/:id/messages?beforeSeq=&afterSeq=&limit=`。
  Response listMessages(Request request) {
    final userId = currentUserId(request);
    final convId = request.params['convId'];
    if (convId == null || convId.isEmpty) {
      throw ApiException.validation('缺少会话 ID');
    }

    final query = request.url.queryParameters;
    final beforeSeq = _parseSeq(query['beforeSeq'], 'beforeSeq');
    final afterSeq = _parseSeq(query['afterSeq'], 'afterSeq');
    final limit = _parseLimit(query['limit']);

    final messages = messageService.listMessages(
      convId: convId,
      userId: userId,
      beforeSeq: beforeSeq,
      afterSeq: afterSeq,
      limit: limit,
    );
    return jsonOk(messages.map((message) => message.toJson()).toList());
  }

  int? _parseSeq(String? raw, String name) {
    if (raw == null) return null;
    final value = int.tryParse(raw);
    if (value == null || value < 0) {
      throw ApiException.validation('$name 必须是非负整数');
    }
    return value;
  }

  int _parseLimit(String? raw) {
    if (raw == null) return 30;
    final value = int.tryParse(raw);
    if (value == null || value < 1 || value > 100) {
      throw ApiException.validation('limit 需为 1–100 的整数');
    }
    return value;
  }
}
