import 'package:sqlite3/sqlite3.dart';

import '../http/api_exception.dart';
import '../models/friend_request.dart';
import '../models/user.dart';
import 'auth_service.dart';

/// 由 `friend_requests` 行构建带 `fromUser` / `toUser` 的申请对象。
FriendRequest buildFriendRequest(
  AuthService authService,
  Map<String, Object?> row,
) {
  final fromId = row['from_id'] as String;
  final toId = row['to_id'] as String;
  final fromUser = authService.getUserById(fromId);
  final toUser = authService.getUserById(toId);
  if (fromUser == null || toUser == null) {
    throw ApiException.notFound('申请关联的用户不存在');
  }
  return FriendRequest(
    id: row['id'] as String,
    fromId: fromId,
    toId: toId,
    status: row['status'] as String,
    message: row['message'] as String?,
    createdAt: row['created_at'] as int,
    fromUser: fromUser,
    toUser: toUser,
  );
}

/// 校验并规范化好友申请验证语：可空，空白视为 `null`，最多 100 字符。
String? validateFriendRequestMessage(Object? value) {
  if (value == null) return null;
  if (value is! String) {
    throw ApiException.validation('验证消息必须是字符串');
  }
  final message = value.trim();
  if (message.isEmpty) return null;
  if (message.runes.length > 100) {
    throw ApiException.validation('验证消息最多 100 个字符');
  }
  return message;
}

/// 转义 SQL LIKE 通配符，配合 `ESCAPE '\'` 做字面量子串匹配。
String escapeLikePattern(String value) {
  return value
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}

/// 查询某一方向（`to_id` / `from_id`）的 pending 申请，按创建时间倒序。
List<FriendRequest> queryPendingFriendRequests(
  Database db,
  AuthService authService,
  String column,
  String userId,
  String columns,
) {
  final rows = db.select(
    'SELECT $columns FROM friend_requests '
    "WHERE $column = ? AND status = 'pending' "
    'ORDER BY created_at DESC, id DESC',
    [userId],
  );
  return rows
      .map(
        (row) => buildFriendRequest(
          authService,
          Map<String, Object?>.from(row),
        ),
      )
      .toList();
}

/// 查询好友列表：在线优先，再按昵称升序，最后按 id 升序。
List<User> listFriendUsers(
  Database db,
  AuthService authService,
  String userId,
) {
  final rows = db.select(
    'SELECT friend_id FROM friendships WHERE user_id = ?',
    [userId],
  );
  final friends = <User>[];
  for (final row in rows) {
    final user = authService.getUserById(row['friend_id'] as String);
    if (user != null) friends.add(user);
  }
  friends.sort((a, b) {
    if (a.online != b.online) return a.online ? -1 : 1;
    final byNickname = a.nickname.compareTo(b.nickname);
    if (byNickname != 0) return byNickname;
    return a.id.compareTo(b.id);
  });
  return friends;
}
