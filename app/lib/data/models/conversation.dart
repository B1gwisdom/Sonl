import 'message.dart';
import 'user.dart';

/// 协议 §2.4 Conversation 模型（createdAt 为 Unix 毫秒）。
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

  bool get isGroup => type == 'group';
  bool get isSingle => type == 'single';

  /// 会话展示名称：单聊取对方昵称，群聊取群名。
  String get title {
    if (isGroup) {
      final groupName = name?.trim() ?? '';
      return groupName.isEmpty ? '群聊' : groupName;
    }
    final peerName = peer?.displayName ?? '';
    return peerName.isEmpty ? '会话' : peerName;
  }

  String? get displayAvatar => isGroup ? avatar : peer?.avatar;

  factory Conversation.fromJson(Map<String, dynamic> json) {
    final memberIds = <String>[
      if (json['memberIds'] is List)
        ...(json['memberIds'] as List).whereType<Object>().map((e) => '$e'),
    ];
    final members = <User>[];
    if (json['members'] is List) {
      for (final raw in json['members'] as List) {
        if (raw is Map) {
          members.add(User.fromJson(raw.cast<String, dynamic>()));
        }
      }
    }
    final lastMessageRaw = json['lastMessage'];
    return Conversation(
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? 'single',
      name: json['name'] as String?,
      avatar: json['avatar'] as String?,
      ownerId: json['ownerId'] as String?,
      memberIds: memberIds,
      members: members,
      peer: json['peer'] is Map
          ? User.fromJson((json['peer'] as Map).cast<String, dynamic>())
          : null,
      lastMessage: lastMessageRaw is Map
          ? Message.fromJson(lastMessageRaw.cast<String, dynamic>())
          : null,
      lastSeq: (json['lastSeq'] as num?)?.toInt() ?? 0,
      unread: (json['unread'] as num?)?.toInt() ?? 0,
      lastMsgAt: (json['lastMsgAt'] as num?)?.toInt() ?? 0,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}
