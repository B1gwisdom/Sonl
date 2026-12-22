import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../http/api_exception.dart';
import '../http/api_response.dart';
import '../http/request_utils.dart';
import '../middleware/auth_middleware.dart';
import '../services/friend_service.dart';

/// 好友关系 REST 路由（需先通过 requireAuth，见 docs/protocol.md §3.4）。
class FriendRoutes {
  FriendRoutes(this.friendService);

  final FriendService friendService;

  /// `GET /api/users/search?q=`。
  Response searchUsers(Request request) {
    final userId = currentUserId(request);
    final items = friendService.searchUsers(
      userId,
      request.url.queryParameters['q'],
    );
    return jsonOk(items);
  }

  /// `POST /api/friends/requests`。
  Future<Response> sendRequest(Request request) async {
    final userId = currentUserId(request);
    final body = await readJsonMap(request);
    final created = friendService.sendRequest(
      fromId: userId,
      toUserId: body['toUserId'],
      message: body['message'],
    );
    return jsonOk(created.toJson());
  }

  /// `GET /api/friends/requests`。
  Response listRequests(Request request) {
    final userId = currentUserId(request);
    final result = friendService.listRequests(userId);
    return jsonOk({
      'incoming': result.incoming.map((r) => r.toJson()).toList(),
      'outgoing': result.outgoing.map((r) => r.toJson()).toList(),
    });
  }

  /// `POST /api/friends/requests/:id/accept`。
  Response accept(Request request) {
    final userId = currentUserId(request);
    final requestId = request.params['requestId'] ?? '';
    final result = friendService.acceptRequest(userId, requestId);
    return jsonOk({
      'friend': result.friend.toJson(),
      'conversation': result.conversation.toJson(),
    });
  }

  /// `POST /api/friends/requests/:id/reject`。
  Response reject(Request request) {
    final userId = currentUserId(request);
    final requestId = request.params['requestId'] ?? '';
    friendService.rejectRequest(userId, requestId);
    return jsonOk({'ok': true});
  }

  /// `GET /api/friends`。
  Response listFriends(Request request) {
    final userId = currentUserId(request);
    final friends = friendService.listFriends(userId);
    return jsonOk(friends.map((user) => user.toJson()).toList());
  }

  /// `DELETE /api/friends/:userId`。
  Response deleteFriend(Request request) {
    final userId = currentUserId(request);
    final friendId = request.params['userId'];
    if (friendId == null || friendId.isEmpty) {
      throw ApiException.validation('缺少用户 ID');
    }
    friendService.deleteFriend(userId, friendId);
    return jsonOk({'ok': true});
  }
}
