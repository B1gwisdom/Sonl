import 'package:sonl/data/models/conversation.dart';
import 'package:sonl/data/models/friend_request.dart';
import 'package:sonl/data/models/message.dart';
import 'package:sonl/data/models/user.dart';
import 'package:sonl/data/repositories/conversation_repository.dart';
import 'package:sonl/data/repositories/friend_repository.dart';
import 'package:sonl/data/repositories/user_repository.dart';

class FakeUserRepository implements UserRepository {
  FakeUserRepository({this.searchResults = const []});

  List<UserSearchItem> searchResults;
  final List<String> queries = [];

  @override
  Future<User> getMe() async => const User(
    id: 'usr_me',
    username: 'me',
    nickname: '我',
    createdAt: 1,
  );

  @override
  Future<User> updateMe({String? nickname, String? avatar, String? bio}) async =>
      getMe();

  @override
  Future<List<UserSearchItem>> searchUsers(String query) async {
    queries.add(query);
    return searchResults;
  }
}

class FakeFriendRepository implements FriendRepository {
  List<User> friends = const [];
  FriendRequestList requests =
      const FriendRequestList(incoming: [], outgoing: []);
  final List<(String, String?)> sent = [];
  final List<String> accepted = [];
  final List<String> rejected = [];
  AcceptFriendResult? acceptResult;

  @override
  Future<List<User>> listFriends() async => friends;

  @override
  Future<FriendRequestList> listRequests() async => requests;

  @override
  Future<FriendRequest> sendRequest(String toUserId, {String? message}) async {
    sent.add((toUserId, message));
    return FriendRequest(
      id: 'fr_new',
      fromId: 'usr_me',
      toId: toUserId,
      status: 'pending',
      message: message,
      createdAt: 1,
    );
  }

  @override
  Future<AcceptFriendResult> acceptRequest(String requestId) async {
    accepted.add(requestId);
    requests = FriendRequestList(
      incoming: requests.incoming
          .where((request) => request.id != requestId)
          .toList(growable: false),
      outgoing: requests.outgoing,
    );
    return acceptResult ??
        AcceptFriendResult(
          friend: const User(
            id: 'usr_2',
            username: 'demo2',
            nickname: '云朵二号',
            createdAt: 1,
          ),
          conversation: const Conversation(
            id: 'conv_single',
            type: 'single',
            memberIds: ['usr_me', 'usr_2'],
            members: [],
            lastSeq: 0,
            unread: 0,
            lastMsgAt: 1,
            createdAt: 1,
          ),
        );
  }

  @override
  Future<void> rejectRequest(String requestId) async {
    rejected.add(requestId);
    requests = FriendRequestList(
      incoming: requests.incoming
          .where((request) => request.id != requestId)
          .toList(growable: false),
      outgoing: requests.outgoing,
    );
  }

  @override
  Future<void> deleteFriend(String userId) async {}
}

class FakeConversationRepository implements ConversationRepository {
  List<Conversation> conversations = const [];
  List<Conversation> groups = const [];
  final List<({String name, List<String> memberIds})> createdGroups = [];
  Conversation? createdGroup;
  final List<(String, int)> reads = [];

  @override
  Future<List<Conversation>> listConversations() async => conversations;

  @override
  Future<List<Conversation>> listGroups() async => groups;

  @override
  Future<Conversation> createSingleConversation(String peerId) async =>
      Conversation(
        id: 'conv_single_$peerId',
        type: 'single',
        memberIds: ['usr_me', peerId],
        members: const [],
        lastSeq: 0,
        unread: 0,
        lastMsgAt: 1,
        createdAt: 1,
      );

  @override
  Future<Conversation> createGroupConversation({
    required String name,
    required List<String> memberIds,
  }) async {
    createdGroups.add((name: name, memberIds: memberIds));
    return createdGroup ??
        Conversation(
          id: 'conv_group_new',
          type: 'group',
          name: name,
          ownerId: 'usr_me',
          memberIds: ['usr_me', ...memberIds],
          members: const [],
          lastSeq: 0,
          unread: 0,
          lastMsgAt: 1,
          createdAt: 1,
        );
  }

  @override
  Future<List<Message>> listMessages(
    String convId, {
    int? beforeSeq,
    int? afterSeq,
    int limit = 30,
  }) async => const [];

  @override
  Future<Conversation> addMembers(String convId, List<String> userIds) async =>
      groups.firstWhere((group) => group.id == convId);

  @override
  Future<void> removeMember(String convId, String userId) async {}

  @override
  Future<void> markRead(String convId, int seq) async {
    reads.add((convId, seq));
  }
}
