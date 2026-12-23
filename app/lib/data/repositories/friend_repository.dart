import '../../core/network/api_client.dart';
import '../models/conversation.dart';
import '../models/friend_request.dart';
import '../models/user.dart';

/// 同意好友申请后的返回：好友 + 复用的单聊会话。
class AcceptFriendResult {
  const AcceptFriendResult({required this.friend, required this.conversation});

  final User friend;
  final Conversation conversation;
}

/// 好友仓储：搜索在 [UserRepository]，此处负责好友与申请。
abstract interface class FriendRepository {
  Future<List<User>> listFriends();

  Future<FriendRequestList> listRequests();

  Future<FriendRequest> sendRequest(String toUserId, {String? message});

  Future<AcceptFriendResult> acceptRequest(String requestId);

  Future<void> rejectRequest(String requestId);

  Future<void> deleteFriend(String userId);
}

class ApiFriendRepository implements FriendRepository {
  ApiFriendRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<User>> listFriends() async {
    final data = await _client.get('/friends');
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(User.fromJson)
        .toList(growable: false);
  }

  @override
  Future<FriendRequestList> listRequests() async {
    final data = await _client.get('/friends/requests');
    return FriendRequestList.fromJson((data as Map).cast<String, dynamic>());
  }

  @override
  Future<FriendRequest> sendRequest(
    String toUserId, {
    String? message,
  }) async {
    final trimmed = message?.trim();
    final data = await _client.post(
      '/friends/requests',
      data: {
        'toUserId': toUserId,
        if (trimmed != null && trimmed.isNotEmpty) 'message': trimmed,
      },
    );
    return FriendRequest.fromJson((data as Map).cast<String, dynamic>());
  }

  @override
  Future<AcceptFriendResult> acceptRequest(String requestId) async {
    final data = await _client.post('/friends/requests/$requestId/accept');
    final map = (data as Map).cast<String, dynamic>();
    return AcceptFriendResult(
      friend: User.fromJson(
        (map['friend'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      conversation: Conversation.fromJson(
        (map['conversation'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
    );
  }

  @override
  Future<void> rejectRequest(String requestId) async {
    await _client.post('/friends/requests/$requestId/reject');
  }

  @override
  Future<void> deleteFriend(String userId) async {
    await _client.delete('/friends/$userId');
  }
}
