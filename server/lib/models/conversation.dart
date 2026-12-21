import 'message.dart';
import 'user.dart';

/// 对外返回的会话模型（docs/protocol.md §2.4）。
class Conversation {
  const Conversation({
    required this.id,
    required this.type,
    this.name,
    this.avatar,
    this.ownerId,
    required this.memberIds,
    required this.members,
    this.peer,
    this.lastMessage,
    required this.lastSeq,
    required this.unread,
    required this.lastMsgAt,
    required this.createdAt,
  });

  final String id;
  final String type;
  final String? name;
  final String? avatar;
  final String? ownerId;
  final List<String> memberIds;
  final List<User> members;
  final User? peer;
  final Message? lastMessage;
  final int lastSeq;
  final int unread;
  final int lastMsgAt;
  final int createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'name': name,
        'avatar': avatar,
        'ownerId': ownerId,
        'memberIds': memberIds,
        'members': members.map((member) => member.toJson()).toList(),
        'peer': peer?.toJson(),
        'lastMessage': lastMessage?.toJson(),
        'lastSeq': lastSeq,
        'unread': unread,
        'lastMsgAt': lastMsgAt,
        'createdAt': createdAt,
      };
}
