import 'package:flutter/material.dart';

import '../chat_message.dart';

/// 根据消息归属和发送状态显示气泡。
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    this.onRetry,
    this.showReceipt = false,
    this.isRead = false,
  });

  final ChatMessage message;
  final VoidCallback? onRetry;
  final bool showReceipt;
  final bool isRead;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: message.isMine
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.78),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              crossAxisAlignment: message.isMine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: message.isMine
                        ? colors.primaryContainer
                        : colors.secondaryContainer,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20),
                      topRight: const Radius.circular(20),
                      bottomLeft: Radius.circular(message.isMine ? 20 : 5),
                      bottomRight: Radius.circular(message.isMine ? 5 : 20),
                    ),
                  ),
                  child: Text(
                    message.content,
                    style: TextStyle(
                      color: message.isMine
                          ? colors.onPrimaryContainer
                          : colors.onSecondaryContainer,
                      fontSize: 16,
                    ),
                  ),
                ),
                if (message.isMine && message.status == MessageStatus.sending)
                  Text('发送中…', style: Theme.of(context).textTheme.labelSmall),
                if (message.isMine &&
                    message.status == MessageStatus.sent &&
                    showReceipt)
                  Text(
                    isRead ? '已读' : '已发送',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                if (message.isMine && message.status == MessageStatus.failed)
                  TextButton.icon(
                    onPressed: onRetry,
                    icon: Icon(
                      Icons.error_outline,
                      color: colors.error,
                      size: 16,
                    ),
                    label: Text(
                      '发送失败 · 重试',
                      style: TextStyle(color: colors.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
