import 'package:sqlite3/sqlite3.dart';

import '../http/api_exception.dart';
import '../models/conversation.dart';
import '../utils/ids.dart';
import '../ws/connection_registry.dart';
import 'auth_service.dart';
import 'conversation_service.dart';

/// 会话创建（单聊/群聊）、群列表与成员管理（docs/protocol.md §3.5 / §4.6）。
class GroupService {
  GroupService({
    required this.db,
    required this.authService,
    required this.conversationService,
    required this.registry,
  });

  final Database db;
  final AuthService authService;
  final ConversationService conversationService;
  final ConnectionRegistry registry;

  /// `POST /api/conversations`：不传 `type` 时按 `single` 处理。
  Conversation createConversation({
    required String userId,
    required Object? type,
    required Object? memberIds,
    required Object? name,
  }) {
    final rawType = type ?? 'single';
    if (rawType is! String || (rawType != 'single' && rawType != 'group')) {
      throw ApiException.validation('type 只能为 single 或 group');
    }
    final members = _parseMemberIds(memberIds).where((id) => id != userId).toList();
    if (rawType == 'single') {
      return _createSingle(userId: userId, memberIds: members, rawMemberIds: memberIds);
    }
    return _createGroup(
      ownerId: userId,
      memberIds: members,
      name: name,
    );
  }

  Conversation _createSingle({
    required String userId,
    required List<String> memberIds,
    required Object? rawMemberIds,
  }) {
    // memberIds 必须恰好为 [peerId]（允许数组里出现的是自己之外的唯一一项）。
    if (rawMemberIds is! List || rawMemberIds.length != 1 || memberIds.isEmpty) {
      throw ApiException.validation('单聊 memberIds 必须恰好包含一个对方用户 ID');
    }
    final peerId = memberIds.single;
    if (peerId == userId) {
      throw ApiException.validation('不能与自己创建单聊');
    }
    if (authService.getUserById(peerId) == null) {
      throw ApiException.notFound('用户不存在');
    }
    if (!conversationService.areFriends(userId, peerId)) {
      throw ApiException.forbidden('对方不是你的好友');
    }
    final result = conversationService.ensureSingleConversationWithStatus(
      creatorId: userId,
      peerId: peerId,
    );
    if (result.created) {
      registry.sendToUser(
        peerId,
        'conversation.new',
        d: {
          'conversation':
              conversationService.getConversation(result.id, peerId).toJson(),
        },
      );
    }
    return conversationService.getConversation(result.id, userId);
  }

  Conversation _createGroup({
    required String ownerId,
    required List<String> memberIds,
    required Object? name,
  }) {
    if (name is! String) {
      throw ApiException.validation('群名不能为空');
    }
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.runes.length > 30) {
      throw ApiException.validation('群名长度需为 1–30 个字符');
    }
    if (memberIds.isEmpty) {
      throw ApiException.validation('群聊至少需要邀请一位成员');
    }
    for (final memberId in memberIds) {
      if (authService.getUserById(memberId) == null) {
        throw ApiException.notFound('成员不存在：$memberId');
      }
      if (!conversationService.areFriends(ownerId, memberId)) {
        throw ApiException.forbidden('只能邀请你的好友加入群聊');
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final convId = generateId('conv_');
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(
        'INSERT INTO conversations '
        '(id, type, name, avatar, owner_id, last_msg_at, created_at) '
        "VALUES (?, 'group', ?, NULL, ?, NULL, ?)",
        [convId, cleanName, ownerId, now],
      );
      db.execute(
        'INSERT INTO conversation_members '
        '(conv_id, user_id, role, joined_at, last_read_seq) '
        "VALUES (?, ?, 'owner', ?, 0)",
        [convId, ownerId, now],
      );
      var offset = 0;
      for (final memberId in memberIds) {
        offset += 1;
        db.execute(
          'INSERT INTO conversation_members '
          '(conv_id, user_id, role, joined_at, last_read_seq) '
          "VALUES (?, ?, 'member', ?, 0)",
          [convId, memberId, now + offset],
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }

    for (final memberId in memberIds) {
      registry.sendToUser(
        memberId,
        'conversation.new',
        d: {
          'conversation':
              conversationService.getConversation(convId, memberId).toJson(),
        },
      );
    }
    return conversationService.getConversation(convId, ownerId);
  }

  /// `GET /api/groups`：仅 `type=group` 的会话。
  List<Conversation> listGroups(String userId) {
    return conversationService
        .listConversations(userId)
        .where((conversation) => conversation.type == 'group')
        .toList();
  }

  /// `POST /api/conversations/:id/members`：邀请成员加入群聊。
  Conversation addMembers({
    required String convId,
    required String operatorId,
    required Object? userIds,
  }) {
    _requireGroup(convId);
    conversationService.requireMember(convId, operatorId);

    final invited = _parseMemberIds(userIds);
    if (invited.isEmpty) {
      throw ApiException.validation('userIds 不能为空');
    }
    for (final id in invited) {
      if (authService.getUserById(id) == null) {
        throw ApiException.notFound('用户不存在：$id');
      }
    }

    final existingRows = db.select(
      'SELECT user_id FROM conversation_members WHERE conv_id = ?',
      [convId],
    );
    final existing =
        existingRows.map((row) => row['user_id'] as String).toSet();
    final toAdd = invited.where((id) => !existing.contains(id)).toList();

    if (toAdd.isNotEmpty) {
      final lastSeqRow = db.select(
        'SELECT COALESCE(MAX(seq), 0) AS last_seq FROM messages WHERE conv_id = ?',
        [convId],
      ).first;
      final lastSeq = lastSeqRow['last_seq'] as int;
      final now = DateTime.now().millisecondsSinceEpoch;
      db.execute('BEGIN IMMEDIATE');
      try {
        var offset = 0;
        for (final id in toAdd) {
          offset += 1;
          db.execute(
            'INSERT INTO conversation_members '
            '(conv_id, user_id, role, joined_at, last_read_seq) '
            "VALUES (?, ?, 'member', ?, ?)",
            [convId, id, now + offset, lastSeq],
          );
        }
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }

      for (final id in toAdd) {
        registry.sendToUser(
          id,
          'conversation.new',
          d: {
            'conversation':
                conversationService.getConversation(convId, id).toJson(),
          },
        );
      }
    }
    return conversationService.getConversation(convId, operatorId);
  }

  /// `DELETE /api/conversations/:id/members/:userId`：退群或群主移除成员。
  void removeMember({
    required String convId,
    required String operatorId,
    required String targetUserId,
  }) {
    _requireGroup(convId);
    conversationService.requireMember(convId, operatorId);

    final operatorRows = db.select(
      'SELECT role FROM conversation_members WHERE conv_id = ? AND user_id = ?',
      [convId, operatorId],
    );
    final operatorRole = operatorRows.first['role'] as String;
    final isSelfLeave = targetUserId == operatorId;

    if (!isSelfLeave) {
      if (operatorRole != 'owner') {
        throw ApiException.forbidden('仅群主可移除其他成员');
      }
      final targetRows = db.select(
        'SELECT 1 FROM conversation_members WHERE conv_id = ? AND user_id = ?',
        [convId, targetUserId],
      );
      if (targetRows.isEmpty) {
        throw ApiException.notFound('成员不存在');
      }
    }

    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(
        'DELETE FROM conversation_members WHERE conv_id = ? AND user_id = ?',
        [convId, targetUserId],
      );
      if (operatorRole == 'owner') {
        final remaining = db.select(
          'SELECT user_id FROM conversation_members WHERE conv_id = ? '
          'ORDER BY joined_at ASC, user_id ASC LIMIT 1',
          [convId],
        );
        if (remaining.isEmpty) {
          db.execute(
            'UPDATE conversations SET owner_id = NULL WHERE id = ?',
            [convId],
          );
        } else {
          final newOwner = remaining.first['user_id'] as String;
          db.execute(
            'UPDATE conversations SET owner_id = ? WHERE id = ?',
            [newOwner, convId],
          );
          db.execute(
            "UPDATE conversation_members SET role = 'owner' "
            'WHERE conv_id = ? AND user_id = ?',
            [convId, newOwner],
          );
        }
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void _requireGroup(String convId) {
    final rows = db.select(
      'SELECT type FROM conversations WHERE id = ?',
      [convId],
    );
    if (rows.isEmpty) {
      throw ApiException.notFound('会话不存在');
    }
    if (rows.first['type'] != 'group') {
      throw ApiException.forbidden('仅群聊支持成员管理');
    }
  }

  List<String> _parseMemberIds(Object? value) {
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
}
