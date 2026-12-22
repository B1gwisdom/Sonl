import 'package:sqlite3/sqlite3.dart';

import '../http/api_exception.dart';
import '../models/conversation.dart';
import '../models/friend_request.dart';
import '../models/user.dart';
import '../utils/ids.dart';
import '../ws/connection_registry.dart';
import 'auth_service.dart';
import 'conversation_helpers.dart';
import 'conversation_service.dart';
import 'friend_helpers.dart';

/// 好友搜索、申请流转、好友列表与删除（docs/protocol.md §3.4 / §4.5）。
class FriendService {
  FriendService({
    required this.db,
    required this.authService,
    required this.conversationService,
    required this.registry,
  });

  final Database db;
  final AuthService authService;
  final ConversationService conversationService;
  final ConnectionRegistry registry;

  static const String _requestColumns =
      'id, from_id, to_id, status, message, created_at';

  /// `GET /api/users/search?q=`：按用户名/昵称子串匹配，排除自己，最多 20 条。
  List<Map<String, dynamic>> searchUsers(
      String currentUserId, String? rawQuery) {
    final q = (rawQuery ?? '').trim();
    if (q.isEmpty) return const [];

    final pattern = '%${escapeLikePattern(q)}%';
    final rows = db.select(
      "SELECT id FROM users "
      "WHERE id != ? AND (lower(username) LIKE lower(?) ESCAPE '\\' "
      "OR lower(nickname) LIKE lower(?) ESCAPE '\\') "
      'ORDER BY username ASC LIMIT 20',
      [currentUserId, pattern, pattern],
    );
    final items = <Map<String, dynamic>>[];
    for (final row in rows) {
      final user = authService.getUserById(row['id'] as String);
      if (user == null) continue;
      items.add({
        ...user.toJson(),
        'isFriend': conversationService.areFriends(currentUserId, user.id),
      });
    }
    return items;
  }

  /// 发送好友申请；重复 pending 幂等返回且不重复推送。
  FriendRequest sendRequest({
    required String fromId,
    required Object? toUserId,
    required Object? message,
  }) {
    if (toUserId is! String || toUserId.trim().isEmpty) {
      throw ApiException.validation('toUserId 不能为空');
    }
    final targetId = toUserId.trim();
    if (targetId == fromId) {
      throw ApiException.validation('不能添加自己为好友');
    }
    final cleanMessage = validateFriendRequestMessage(message);
    if (authService.getUserById(targetId) == null) {
      throw ApiException.notFound('用户不存在');
    }
    if (conversationService.areFriends(fromId, targetId)) {
      throw ApiException.validation('已经是好友');
    }

    final reversePending = db.select(
      'SELECT $_requestColumns FROM friend_requests '
      "WHERE from_id = ? AND to_id = ? AND status = 'pending' LIMIT 1",
      [targetId, fromId],
    );
    if (reversePending.isNotEmpty) {
      throw ApiException.validation('对方已向你发送申请，请直接同意');
    }

    final existingPending = db.select(
      'SELECT $_requestColumns FROM friend_requests '
      "WHERE from_id = ? AND to_id = ? AND status = 'pending' LIMIT 1",
      [fromId, targetId],
    );
    if (existingPending.isNotEmpty) {
      return buildFriendRequest(
        authService,
        Map<String, Object?>.from(existingPending.first),
      );
    }

    final id = generateId('fr_');
    final now = DateTime.now().millisecondsSinceEpoch;
    db.execute(
      'INSERT INTO friend_requests (id, from_id, to_id, status, message, created_at) '
      "VALUES (?, ?, ?, 'pending', ?, ?)",
      [id, fromId, targetId, cleanMessage, now],
    );
    final request = buildFriendRequest(authService, {
      'id': id,
      'from_id': fromId,
      'to_id': targetId,
      'status': 'pending',
      'message': cleanMessage,
      'created_at': now,
    });
    registry.sendToUser(
      targetId,
      'friend.request',
      d: {'request': request.toJson()},
    );
    return request;
  }

  /// `GET /api/friends/requests`：仅 pending，按创建时间倒序。
  ({List<FriendRequest> incoming, List<FriendRequest> outgoing}) listRequests(
    String userId,
  ) {
    return (
      incoming: queryPendingFriendRequests(
        db,
        authService,
        'to_id',
        userId,
        _requestColumns,
      ),
      outgoing: queryPendingFriendRequests(
        db,
        authService,
        'from_id',
        userId,
        _requestColumns,
      ),
    );
  }

  /// 同意好友申请：事务内更新申请、写双向好友、复用或新建单聊，并推送申请人。
  ({User friend, Conversation conversation}) acceptRequest(
    String userId,
    String requestId,
  ) {
    final rows = db.select(
      'SELECT $_requestColumns FROM friend_requests WHERE id = ?',
      [requestId],
    );
    if (rows.isEmpty) {
      throw ApiException.notFound('好友申请不存在');
    }
    final row = Map<String, Object?>.from(rows.first);
    if (row['to_id'] != userId) {
      throw ApiException.forbidden('无权处理该申请');
    }
    if (row['status'] != 'pending') {
      throw ApiException.validation('该申请已处理');
    }

    final fromId = row['from_id'] as String;
    final now = DateTime.now().millisecondsSinceEpoch;
    final String convId;
    db.execute('BEGIN IMMEDIATE');
    try {
      final changed = db.select(
        "SELECT status FROM friend_requests WHERE id = ? AND status = 'pending'",
        [requestId],
      );
      if (changed.isEmpty) {
        throw ApiException.validation('该申请已处理');
      }
      db.execute(
        "UPDATE friend_requests SET status = 'accepted' WHERE id = ?",
        [requestId],
      );
      for (final pair in [
        [fromId, userId],
        [userId, fromId],
      ]) {
        db.execute(
          'INSERT OR IGNORE INTO friendships (user_id, friend_id, created_at) '
          'VALUES (?, ?, ?)',
          [pair[0], pair[1], now],
        );
      }
      final existing = conversationService.findSingleConversationId(
        fromId,
        userId,
      );
      if (existing != null) {
        convId = existing;
      } else {
        convId = insertSingleConversationRows(
          db,
          creatorId: fromId,
          peerId: userId,
          now: now,
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {
        // 事务已结束，忽略。
      }
      rethrow;
    }

    final accepted = buildFriendRequest(authService, {
      ...row,
      'status': 'accepted',
    });
    final conversationForRequester =
        conversationService.getConversation(convId, fromId);
    registry.sendToUser(
      fromId,
      'friend.request',
      d: {
        'request': accepted.toJson(),
        'conversation': conversationForRequester.toJson(),
      },
    );
    return (
      friend: accepted.fromUser,
      conversation: conversationService.getConversation(convId, userId),
    );
  }

  /// 拒绝好友申请：仅被申请人可操作，并向申请人推送结果。
  void rejectRequest(String userId, String requestId) {
    final rows = db.select(
      'SELECT $_requestColumns FROM friend_requests WHERE id = ?',
      [requestId],
    );
    if (rows.isEmpty) {
      throw ApiException.notFound('好友申请不存在');
    }
    final row = Map<String, Object?>.from(rows.first);
    if (row['to_id'] != userId) {
      throw ApiException.forbidden('无权处理该申请');
    }
    if (row['status'] != 'pending') {
      throw ApiException.validation('该申请已处理');
    }
    db.execute(
      "UPDATE friend_requests SET status = 'rejected' WHERE id = ?",
      [requestId],
    );
    final rejected = buildFriendRequest(authService, {
      ...row,
      'status': 'rejected',
    });
    registry.sendToUser(
      rejected.fromId,
      'friend.request',
      d: {'request': rejected.toJson()},
    );
  }

  /// `GET /api/friends`：好友 `User[]`，在线优先，再按昵称升序。
  List<User> listFriends(String userId) {
    return listFriendUsers(db, authService, userId);
  }

  /// `DELETE /api/friends/:userId`：删除双向好友关系，保留已有会话。
  void deleteFriend(String userId, String friendId) {
    if (userId == friendId ||
        !conversationService.areFriends(userId, friendId)) {
      throw ApiException.notFound('对方不是你的好友');
    }
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(
        'DELETE FROM friendships WHERE (user_id = ? AND friend_id = ?) '
        'OR (user_id = ? AND friend_id = ?)',
        [userId, friendId, friendId, userId],
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
}
