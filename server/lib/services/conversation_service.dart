import 'package:sqlite3/sqlite3.dart';

import '../http/api_exception.dart';
import '../models/conversation.dart';
import '../models/message.dart';
import '../models/user.dart';
import '../utils/ids.dart';
import 'auth_service.dart';

/// 会话读取、成员校验与单聊会话复用（docs/protocol.md §2.4 / §3.5）。
class ConversationService {
  ConversationService({required this.db, required this.authService});

  final Database db;
  final AuthService authService;

  bool conversationExists(String convId) {
    return db.select(
      'SELECT 1 FROM conversations WHERE id = ? LIMIT 1',
      [convId],
    ).isNotEmpty;
  }

  bool isMember(String convId, String userId) {
    return db.select(
      'SELECT 1 FROM conversation_members WHERE conv_id = ? AND user_id = ? LIMIT 1',
      [convId, userId],
    ).isNotEmpty;
  }

  /// 校验会话存在且 [userId] 是其成员：不存在 404，非成员 403。
  void requireMember(String convId, String userId) {
    if (!conversationExists(convId)) {
      throw ApiException.notFound('会话不存在');
    }
    if (!isMember(convId, userId)) {
      throw ApiException.forbidden('你不是该会话成员');
    }
  }

  bool areFriends(String userId, String friendId) {
    return db.select(
      'SELECT 1 FROM friendships WHERE user_id = ? AND friend_id = ? LIMIT 1',
      [userId, friendId],
    ).isNotEmpty;
  }

  /// 单聊消息发送前校验双方仍是好友，否则 403（“对方已不是你的好友”）。
  void requireSingleFriend(String convId, String userId) {
    final typeRows = db.select(
      'SELECT type FROM conversations WHERE id = ?',
      [convId],
    );
    if (typeRows.isEmpty || typeRows.first['type'] != 'single') return;

    final peerRows = db.select(
      'SELECT user_id FROM conversation_members WHERE conv_id = ? AND user_id != ? LIMIT 1',
      [convId, userId],
    );
    if (peerRows.isEmpty) {
      throw ApiException.forbidden('对方已不是你的好友');
    }
    final peerId = peerRows.first['user_id'] as String;
    if (!areFriends(userId, peerId)) {
      throw ApiException.forbidden('对方已不是你的好友');
    }
  }

  /// 按 `lastMsgAt` 倒序列出 [userId] 所在会话，字段见协议 §2.4。
  List<Conversation> listConversations(String userId) {
    final rows = db.select('''
      SELECT c.id, c.type, c.name, c.avatar, c.owner_id, c.last_msg_at, c.created_at
      FROM conversations c
      JOIN conversation_members cm ON cm.conv_id = c.id AND cm.user_id = ?
      ORDER BY COALESCE(c.last_msg_at, c.created_at) DESC, c.created_at DESC
    ''', [userId]);
    return rows
        .map((row) => _buildConversation(
              Map<String, Object?>.from(row),
              userId,
            ))
        .toList();
  }

  /// 返回对 [userId] 可见的单个会话；非成员/不存在抛对应错误。
  Conversation getConversation(String convId, String userId) {
    requireMember(convId, userId);
    final rows = db.select(
      'SELECT id, type, name, avatar, owner_id, last_msg_at, created_at '
      'FROM conversations WHERE id = ?',
      [convId],
    );
    if (rows.isEmpty) {
      throw ApiException.notFound('会话不存在');
    }
    return _buildConversation(
      Map<String, Object?>.from(rows.first),
      userId,
    );
  }

  /// 查找两人之间已有的单聊会话 ID；没有则返回 null。
  String? findSingleConversationId(String userId, String peerId) {
    if (userId == peerId) return null;
    final rows = db.select('''
      SELECT c.id
      FROM conversations c
      JOIN conversation_members m1 ON m1.conv_id = c.id AND m1.user_id = ?
      JOIN conversation_members m2 ON m2.conv_id = c.id AND m2.user_id = ?
      WHERE c.type = 'single'
        AND (SELECT COUNT(*) FROM conversation_members cm WHERE cm.conv_id = c.id) = 2
      ORDER BY c.created_at ASC
      LIMIT 1
    ''', [userId, peerId]);
    return rows.isEmpty ? null : rows.first['id'] as String;
  }

  /// 复用或创建 [creatorId] 与 [peerId] 的单聊会话，返回会话 ID。
  String ensureSingleConversation({
    required String creatorId,
    required String peerId,
  }) {
    final existing = findSingleConversationId(creatorId, peerId);
    if (existing != null) return existing;

    final now = DateTime.now().millisecondsSinceEpoch;
    final convId = generateId('conv_');
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(
        'INSERT INTO conversations '
        '(id, type, name, avatar, owner_id, last_msg_at, created_at) '
        "VALUES (?, 'single', NULL, NULL, NULL, NULL, ?)",
        [convId, now],
      );
      for (final userId in [creatorId, peerId]) {
        db.execute(
          'INSERT INTO conversation_members '
          '(conv_id, user_id, role, joined_at, last_read_seq) '
          "VALUES (?, ?, 'member', ?, 0)",
          [convId, userId, now],
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    return convId;
  }

  Conversation _buildConversation(
    Map<String, Object?> row,
    String userId,
  ) {
    final convId = row['id'] as String;
    final type = row['type'] as String;
    final createdAt = row['created_at'] as int;

    final memberRows = db.select('''
      SELECT u.id, u.username, u.nickname, u.avatar, u.bio,
             u.created_at, u.last_seen_at
      FROM conversation_members cm
      JOIN users u ON u.id = cm.user_id
      WHERE cm.conv_id = ?
      ORDER BY cm.joined_at ASC, u.id ASC
    ''', [convId]);
    final members = <User>[];
    for (final memberRow in memberRows) {
      final id = memberRow['id'] as String;
      members.add(
        User.fromRow(
          Map<String, Object?>.from(memberRow),
          online: authService.isOnline(id),
        ),
      );
    }

    User? peer;
    if (type == 'single') {
      for (final member in members) {
        if (member.id != userId) {
          peer = member;
          break;
        }
      }
    }

    final lastMsgRows = db.select(
      'SELECT id, conv_id, sender_id, seq, type, content, client_msg_id, created_at '
      'FROM messages WHERE conv_id = ? ORDER BY seq DESC LIMIT 1',
      [convId],
    );
    final lastMessage = lastMsgRows.isEmpty
        ? null
        : Message.fromRow(Map<String, Object?>.from(lastMsgRows.first));

    final lastSeqRow = db.select(
      'SELECT COALESCE(MAX(seq), 0) AS last_seq FROM messages WHERE conv_id = ?',
      [convId],
    ).first;
    final lastSeq = lastSeqRow['last_seq'] as int;

    final readRow = db.select(
      'SELECT last_read_seq FROM conversation_members '
      'WHERE conv_id = ? AND user_id = ?',
      [convId, userId],
    ).first;
    final lastReadSeq = readRow['last_read_seq'] as int;

    final unreadRow = db.select(
      'SELECT COUNT(*) AS cnt FROM messages '
      'WHERE conv_id = ? AND seq > ? AND sender_id != ?',
      [convId, lastReadSeq, userId],
    ).first;
    final unread = unreadRow['cnt'] as int;

    return Conversation(
      id: convId,
      type: type,
      name: row['name'] as String?,
      avatar: row['avatar'] as String?,
      ownerId: row['owner_id'] as String?,
      memberIds: members.map((member) => member.id).toList(),
      members: members,
      peer: peer,
      lastMessage: lastMessage,
      lastSeq: lastSeq,
      unread: unread,
      lastMsgAt: row['last_msg_at'] as int? ?? createdAt,
      createdAt: createdAt,
    );
  }
}
