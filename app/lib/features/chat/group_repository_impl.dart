import '../../data/models/conversation.dart';
import '../../data/repositories/conversation_repository.dart';
import '../../data/repositories/friend_repository.dart';
import 'group_member.dart';
import 'group_repository.dart';

/// 群详情 REST 实现：好友列表取 B 的好友接口，邀请/退群走会话成员接口。
class ApiGroupRepository implements GroupRepository {
  ApiGroupRepository({
    required ConversationRepository conversations,
    required FriendRepository friends,
    required ChatGroup initialGroup,
  }) : _conversations = conversations,
       _friends = friends,
       _group = initialGroup;

  final ConversationRepository _conversations;
  final FriendRepository _friends;
  ChatGroup _group;

  @override
  Future<List<GroupMember>> listFriends() async {
    final friends = await _friends.listFriends();
    return friends
        .map(
          (user) => GroupMember(
            id: user.id,
            nickname: user.displayName,
            avatar: user.avatar,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<ChatGroup> invite(String groupId, List<String> memberIds) async {
    if (groupId != _group.id) throw StateError('群聊不可用');
    final conversation = await _conversations.addMembers(groupId, memberIds);
    _group = _mergeConversation(conversation);
    return _group;
  }

  ChatGroup _mergeConversation(Conversation conversation) {
    final memberMap = <String, GroupMember>{
      for (final member in _group.members) member.id: member,
    };
    for (final user in conversation.members) {
      memberMap[user.id] = GroupMember(
        id: user.id,
        nickname: user.displayName,
        avatar: user.avatar,
      );
    }
    // 服务端返回未携带完整成员对象时，至少保留原有成员而不清空。
    final name = conversation.name?.trim() ?? '';
    return ChatGroup(
      id: _group.id,
      name: name.isEmpty ? _group.name : name,
      currentUserId: _group.currentUserId,
      avatar: conversation.avatar ?? _group.avatar,
      members: memberMap.values.toList(growable: false),
    );
  }

  @override
  Future<void> leave(String groupId, String userId) async {
    if (groupId != _group.id) throw StateError('群聊不可用');
    await _conversations.removeMember(groupId, userId);
  }
}
