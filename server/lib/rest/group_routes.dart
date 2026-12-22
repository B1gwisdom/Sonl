import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../http/api_exception.dart';
import '../http/api_response.dart';
import '../http/request_utils.dart';
import '../middleware/auth_middleware.dart';
import '../services/group_service.dart';

/// 会话创建、群列表与群成员管理 REST 路由（docs/protocol.md §3.5）。
class GroupRoutes {
  GroupRoutes(this.groupService);

  final GroupService groupService;

  /// `POST /api/conversations`。
  Future<Response> createConversation(Request request) async {
    final userId = currentUserId(request);
    final body = await readJsonMap(request);
    final conversation = groupService.createConversation(
      userId: userId,
      type: body['type'],
      memberIds: body['memberIds'],
      name: body['name'],
    );
    return jsonOk(conversation.toJson());
  }

  /// `GET /api/groups`。
  Response listGroups(Request request) {
    final userId = currentUserId(request);
    final groups = groupService.listGroups(userId);
    return jsonOk(groups.map((g) => g.toJson()).toList());
  }

  /// `POST /api/conversations/:id/members`。
  Future<Response> addMembers(Request request) async {
    final userId = currentUserId(request);
    final convId = request.params['convId'];
    if (convId == null || convId.isEmpty) {
      throw ApiException.validation('缺少会话 ID');
    }
    final body = await readJsonMap(request);
    final conversation = groupService.addMembers(
      convId: convId,
      operatorId: userId,
      userIds: body['userIds'],
    );
    return jsonOk(conversation.toJson());
  }

  /// `DELETE /api/conversations/:id/members/:userId`。
  Response removeMember(Request request) {
    final userId = currentUserId(request);
    final convId = request.params['convId'];
    if (convId == null || convId.isEmpty) {
      throw ApiException.validation('缺少会话 ID');
    }
    final targetUserId = request.params['userId'];
    if (targetUserId == null || targetUserId.isEmpty) {
      throw ApiException.validation('缺少用户 ID');
    }
    groupService.removeMember(
      convId: convId,
      operatorId: userId,
      targetUserId: targetUserId,
    );
    return jsonOk({'ok': true});
  }
}
