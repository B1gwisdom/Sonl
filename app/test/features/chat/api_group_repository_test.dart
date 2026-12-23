import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/data/models/conversation.dart';
import 'package:sonl/data/models/message.dart';
import 'package:sonl/data/models/user.dart';
import 'package:sonl/data/repositories/conversation_repository.dart';
import 'package:sonl/data/repositories/friend_repository.dart';
import 'package:sonl/features/chat/group_member.dart';
import 'package:sonl/features/chat/group_repository_impl.dart';

import '../../support/fakes.dart';

class _FakeConversationRepository implements ConversationRepository {
  Conversation conversation = const Conversation(
    id: 'conv_group',
    type: 'group',
    name: '学习群',
    ownerId: 'usr_me',
    memberIds: ['usr_me', 'usr_2', 'usr_3'],
    members: [
      User(id: 'usr_me', username: 'me', nickname: '我', createdAt: 1),
      User(id: 'usr_2', username: 'demo2', nickname: '云朵二号', createdAt: 1),
      User(id: 'usr_3', username: 'demo3', nickname: '小满', createdAt: 1),
    ],
    lastSeq: 0,
    unread: 0,
    lastMsgAt: 1,
    createdAt: 1,
  );
  final List<(String, List<String>)> invited = [];
  final List<(String, String)> removed = [];

  @override
  Future<Conversation> addMembers(String convId, List<String> userIds) async {
    invited.add((convId, userIds));
    return conversation;
  }

  @override
  Future<void> removeMember(String convId, String userId) async {
    removed.add((convId, userId));
  }

  @override
  Future<List<Conversation>> listConversations() async => [conversation];

  @override
  Future<List<Conversation>> listGroups() async => [conversation];

  @override
  Future<Conversation> createSingleConversation(String peerId) =>
      throw UnimplementedError();

  @override
  Future<Conversation> createGroupConversation({
    required String name,
    required List<String> memberIds,
  }) => throw UnimplementedError();

  @override
  Future<List<Message>> listMessages(
    String convId, {
    int? beforeSeq,
    int? afterSeq,
    int limit = 30,
  }) async => const [];

  @override
  Future<void> markRead(String convId, int seq) async {}
}

class _FakeFriendRepository extends FakeFriendRepository {
  @override
  Future<List<User>> listFriends() async => const [
    User(id: 'usr_2', username: 'demo2', nickname: '云朵二号', createdAt: 1),
    User(id: 'usr_3', username: 'demo3', nickname: '小满', createdAt: 1),
  ];
}

void main() {
  test('ApiGroupRepository 通过 REST 列出好友、邀请成员并退群', () async {
    final conversations = _FakeConversationRepository();
    final repository = ApiGroupRepository(
      conversations: conversations,
      friends: _FakeFriendRepository(),
      initialGroup: ChatGroup(
        id: 'conv_group',
        name: '学习群',
        currentUserId: 'usr_me',
        members: const [
          GroupMember(id: 'usr_me', nickname: '我'),
          GroupMember(id: 'usr_2', nickname: '云朵二号'),
        ],
      ),
    );

    final friends = await repository.listFriends();
    expect(friends.map((f) => f.id), ['usr_2', 'usr_3']);

    final updated = await repository.invite('conv_group', ['usr_3']);
    expect(conversations.invited, hasLength(1));
    expect(conversations.invited.single.$1, 'conv_group');
    expect(conversations.invited.single.$2, ['usr_3']);
    expect(updated.members.map((m) => m.id), ['usr_me', 'usr_2', 'usr_3']);
    expect(updated.members.last.nickname, '小满');

    await repository.leave('conv_group', 'usr_me');
    expect(conversations.removed, [('conv_group', 'usr_me')]);
  });
}
