import 'user.dart';

/// 好友申请模型（docs/protocol.md §2.2）。
class FriendRequest {
  const FriendRequest({
    required this.id,
    required this.fromId,
    required this.toId,
    required this.status,
    this.message,
    required this.createdAt,
    required this.fromUser,
    required this.toUser,
  });

  final String id;
  final String fromId;
  final String toId;
  final String status;
  final String? message;
  final int createdAt;
  final User fromUser;
  final User toUser;

  Map<String, dynamic> toJson() => {
        'id': id,
        'fromId': fromId,
        'toId': toId,
        'status': status,
        'message': message,
        'createdAt': createdAt,
        'fromUser': fromUser.toJson(),
        'toUser': toUser.toJson(),
      };
}
