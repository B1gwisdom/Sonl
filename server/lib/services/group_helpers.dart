import 'package:sqlite3/sqlite3.dart';

import '../http/api_exception.dart';

/// 解析并去重成员 ID 数组，保留首次出现的顺序。
List<String> parseMemberIds(Object? value) {
  if (value is! List) {
    throw ApiException.validation('memberIds/userIds 必须是数组');
  }
  final result = <String>[];
  final seen = <String>{};
  for (final item in value) {
    if (item is! String || item.trim().isEmpty) {
      throw ApiException.validation('成员 ID 必须是非空字符串');
    }
    final id = item.trim();
    if (seen.add(id)) result.add(id);
  }
  return result;
}

/// 校验会话存在且为群聊：不存在 404，非群聊 403。
void requireGroupConversation(Database db, String convId) {
  final rows = db.select('SELECT type FROM conversations WHERE id = ?', [
    convId,
  ]);
  if (rows.isEmpty) {
    throw ApiException.notFound('会话不存在');
  }
  if (rows.first['type'] != 'group') {
    throw ApiException.forbidden('仅群聊支持成员管理');
  }
}
