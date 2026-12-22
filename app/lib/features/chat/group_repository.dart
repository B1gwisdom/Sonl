import 'group_member.dart';

/// 由调用方替换为群聊数据接口的实现。
abstract interface class GroupRepository {
  Future<List<GroupMember>> listFriends();
  Future<ChatGroup> invite(String groupId, List<String> memberIds);
  Future<void> leave(String groupId, String userId);
}

/// 仅在内存中更新群成员。
class MockGroupRepository implements GroupRepository {
  MockGroupRepository(this._group, List<GroupMember> friends)
    : _friends = List.of(friends);

  ChatGroup _group;
  final List<GroupMember> _friends;
  bool _left = false;

  @override
  Future<List<GroupMember>> listFriends() async => List.unmodifiable(_friends);

  @override
  Future<ChatGroup> invite(String groupId, List<String> memberIds) async {
    if (_left || groupId != _group.id) throw StateError('群聊不可用');
    final members = List<GroupMember>.of(_group.members);
    final existing = members.map((member) => member.id).toSet();
    for (final id in memberIds.toSet()) {
      if (existing.contains(id)) continue;
      final friend = _friends.where((member) => member.id == id).firstOrNull;
      if (friend == null) throw StateError('好友不存在');
      members.add(friend);
      existing.add(id);
    }
    return _group = _group.withMembers(members);
  }

  @override
  Future<void> leave(String groupId, String userId) async {
    if (_left || groupId != _group.id || userId != _group.currentUserId) {
      throw StateError('无法退出群聊');
    }
    _left = true;
  }
}

/// 演示使用的群和好友数据。
({ChatGroup group, GroupRepository repository}) createDemoGroup() {
  const me = GroupMember(id: 'me', nickname: '我');
  const friends = [
    GroupMember(id: 'peer-1', nickname: '云朵二号'),
    GroupMember(id: 'peer-2', nickname: '小满'),
    GroupMember(id: 'peer-3', nickname: '桃桃'),
    GroupMember(id: 'peer-4', nickname: '星星'),
  ];
  final group = ChatGroup(
    id: 'demo-group',
    name: '周末小分队',
    currentUserId: me.id,
    members: [me, friends[0], friends[1]],
  );
  return (group: group, repository: MockGroupRepository(group, friends));
}
