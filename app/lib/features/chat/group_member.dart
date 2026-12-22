/// 群成员的展示数据，头像为空时使用默认头像。
class GroupMember {
  const GroupMember({required this.id, required this.nickname, this.avatar});

  final String id;
  final String nickname;
  final String? avatar;
}

/// 群聊详情的不可变快照。
class ChatGroup {
  ChatGroup({
    required this.id,
    required this.name,
    required this.currentUserId,
    required List<GroupMember> members,
    this.avatar,
  }) : members = List.unmodifiable(members);

  final String id;
  final String name;
  final String currentUserId;
  final String? avatar;
  final List<GroupMember> members;

  ChatGroup withMembers(List<GroupMember> members) => ChatGroup(
    id: id,
    name: name,
    currentUserId: currentUserId,
    members: members,
    avatar: avatar,
  );
}
