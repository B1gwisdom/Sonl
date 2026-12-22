import 'dart:io';

import '../../http/api_exception.dart';
import '../../services/conversation_service.dart';
import '../connection_registry.dart';
import '../frames.dart';

/// 已认证连接的已读帧处理器：`msg.read`（docs/protocol.md §4.4）。
class ReadHandler {
  ReadHandler({required this.conversationService, required this.registry});

  final ConversationService conversationService;
  final ConnectionRegistry registry;

  /// 处理 C→S `msg.read`：更新 `last_read_seq` 并向其他在线成员广播 `msg.read`。
  void handleRead(WsConnection connection, WsFrame frame) {
    try {
      final convId = frame.d['convId'];
      final result = conversationService.markRead(
        convId: convId,
        userId: connection.userId,
        seq: frame.d['seq'],
      );
      final convIdStr = (convId as String).trim();
      for (final recipientId in result.recipientIds) {
        registry.sendToUser(
          recipientId,
          'msg.read',
          d: {
            'convId': convIdStr,
            'userId': connection.userId,
            'seq': result.seq,
          },
        );
      }
    } on ApiException catch (error) {
      connection.sendError(error.code, error.message, refId: frame.id);
    } catch (error, stackTrace) {
      stderr.writeln('[ERROR] WS msg.read 处理失败: $error\n$stackTrace');
      connection.sendError('INTERNAL', '服务端内部错误，请稍后重试',
          refId: frame.id);
    }
  }
}
