import 'package:flutter/material.dart';

import '../chat_message.dart';
import 'group_member_tile.dart';
import 'message_bubble.dart';

/// 群成员的消息显示头像和昵称，消息内容复用单聊气泡。
class GroupMessageBubble extends StatelessWidget {
  const GroupMessageBubble({super.key, required this.message, this.onRetry});

  final ChatMessage message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (message.isMine) {
      return MessageBubble(message: message, onRetry: onRetry);
    }
    final name = message.senderNickname ?? '群成员';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 12, top: 6),
          child: GroupAvatar(
            name: name,
            avatar: message.senderAvatar,
            radius: 17,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 4),
                child: Text(
                  name,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
              MessageBubble(message: message, onRetry: onRetry),
            ],
          ),
        ),
      ],
    );
  }
}
