import 'dart:io';

import '../../http/api_exception.dart';
import '../../services/message_service.dart';
import '../connection_registry.dart';
import '../frames.dart';

/// 已认证连接的消息帧处理器：`msg.send`（docs/protocol.md §4.3）。
class MessageHandler {
  MessageHandler({required this.messageService, required this.registry});

  final MessageService messageService;
  final ConnectionRegistry registry;

  /// 处理 `msg.send`：成功回 `msg.ack` 并向其他在线成员推 `msg.new`；失败回 `err`。
  void handleSend(WsConnection connection, WsFrame frame) {
    try {
      final d = frame.d;
      final result = messageService.sendMessage(
        senderId: connection.userId,
        clientMsgId: d['clientMsgId'],
        convId: d['convId'],
        type: d['type'],
        content: d['content'],
      );

      connection.send('msg.ack', id: frame.id, d: result.ackData());

      // 幂等重发只补 ack，不重复推 msg.new。
      if (result.duplicate) return;
      final messageJson = result.message.toJson();
      for (final recipientId in result.recipientIds) {
        registry.sendToUser(
          recipientId,
          'msg.new',
          d: {'message': messageJson},
        );
      }
    } on ApiException catch (error) {
      connection.sendError(error.code, error.message, refId: frame.id);
    } catch (error, stackTrace) {
      stderr.writeln('[ERROR] WS msg.send 处理失败: $error\n$stackTrace');
      connection.sendError('INTERNAL', '服务端内部错误，请稍后重试', refId: frame.id);
    }
  }
}
