import 'user.dart';

/// 协议 §2.2 FriendRequest 模型。
class FriendRequest {
  const FriendRequest({
    required this.id,
    required this.fromId,
    required this.toId,
    required this.status,
    this.message,
    required this.createdAt,
    this.fromUser,
    this.toUser,
  });

  final String id;
  final String fromId;
  final String toId;
  final String status;
  final String? message;
  final int createdAt;
  final User? fromUser;
  final User? toUser;

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isRejected => status == 'rejected';

  factory FriendRequest.fromJson(Map<String, dynamic> json) {
    return FriendRequest(
      id: json['id'] as String? ?? '',
      fromId: json['fromId'] as String? ?? '',
      toId: json['toId'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      message: json['message'] as String?,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      fromUser: json['fromUser'] is Map
          ? User.fromJson(
              (json['fromUser'] as Map).cast<String, dynamic>(),
            )
          : null,
      toUser: json['toUser'] is Map
          ? User.fromJson((json['toUser'] as Map).cast<String, dynamic>())
          : null,
    );
  }
}

/// 好友申请列表（pending 状态）。
class FriendRequestList {
  const FriendRequestList({required this.incoming, required this.outgoing});

  final List<FriendRequest> incoming;
  final List<FriendRequest> outgoing;

  factory FriendRequestList.fromJson(Map<String, dynamic> json) {
    List<FriendRequest> parse(Object? raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(FriendRequest.fromJson)
          .toList(growable: false);
    }

    return FriendRequestList(
      incoming: parse(json['incoming']),
      outgoing: parse(json['outgoing']),
    );
  }
}
