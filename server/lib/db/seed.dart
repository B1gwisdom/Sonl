import 'package:sqlite3/sqlite3.dart';

import '../config.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/conversation_service.dart';
import '../utils/ids.dart';
import 'schema.dart';

/// 演示种子数据结果（docs/protocol.md §7）。
class SeedResult {
  const SeedResult({
    required this.users,
    required this.demo1Demo2ConversationId,
    this.groupConversationId = '',
    this.singleConversationIds = const {},
    this.historyMessageCount = 0,
    this.insertedMessageCount = 0,
  });

  final Map<String, User> users;
  final String demo1Demo2ConversationId;
  final String groupConversationId;

  /// 单聊会话 ID，键为 `demo1-demo2`、`demo1-demo3`、`demo2-demo3`。
  final Map<String, String> singleConversationIds;

  /// 历史消息总数目标（群聊 40% + 每个单聊平分剩余 60%）。
  final int historyMessageCount;

  /// 本次实际新插入的历史消息条数（重复执行时为 0）。
  final int insertedMessageCount;
}

const String _seedGroupName = '云朵小分队';

const List<String> _seedTexts = [
  '大家好，今天也要开心聊天',
  '周末一起去看看云吧',
  '演示消息：项目进度同步中',
  'Rive 动画已经准备好了',
  '记得把实验报告写完',
  'Flutter 页面越来越完整了',
  'WebSocket 实时消息真快',
  '晚点一起复盘今天的进展',
  '这条消息可以用来试试搜索',
  '云朵小分队集合啦',
];

/// 幂等写入 D3 演示 seed：
/// `demo1` / `demo2` / `demo3`（口令 `123456`）、三人互为好友、
/// 3 个单聊 + 1 个三人群、总计 [historyMessageCount] 条历史消息（默认 50）。
/// 扩容时传入更大的 [historyMessageCount] 即可，已存在消息按 `clientMsgId` 跳过。
SeedResult seedDemoData(
  Database db,
  ServerConfig config, {
  int historyMessageCount = 50,
}) {
  initSchema(db);
  final authService = AuthService(db: db, config: config);
  final conversationService = ConversationService(
    db: db,
    authService: authService,
  );

  const accounts = [
    ('demo1', '云朵一号'),
    ('demo2', '云朵二号'),
    ('demo3', '云朵三号'),
  ];
  final users = <String, User>{};
  for (final (username, nickname) in accounts) {
    final existing = db.select(
      'SELECT id FROM users WHERE lower(username) = lower(?) LIMIT 1',
      [username],
    );
    if (existing.isEmpty) {
      final result = authService.register(
        username: username,
        password: '123456',
        nickname: nickname,
      );
      users[username] = result.user;
    } else {
      final user = authService.getUserById(existing.first['id'] as String);
      if (user != null) users[username] = user;
    }
  }

  final demo1 = users['demo1']!;
  final demo2 = users['demo2']!;
  final demo3 = users['demo3']!;
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final pair in [
    [demo1.id, demo2.id],
    [demo2.id, demo1.id],
    [demo1.id, demo3.id],
    [demo3.id, demo1.id],
    [demo2.id, demo3.id],
    [demo3.id, demo2.id],
  ]) {
    db.execute(
      'INSERT OR IGNORE INTO friendships (user_id, friend_id, created_at) '
      'VALUES (?, ?, ?)',
      [pair[0], pair[1], now],
    );
  }

  final conv12 = conversationService.ensureSingleConversation(
    creatorId: demo1.id,
    peerId: demo2.id,
  );
  final conv13 = conversationService.ensureSingleConversation(
    creatorId: demo1.id,
    peerId: demo3.id,
  );
  final conv23 = conversationService.ensureSingleConversation(
    creatorId: demo2.id,
    peerId: demo3.id,
  );
  final groupConvId = _ensureSeedGroup(
    db,
    ownerId: demo1.id,
    memberIds: [demo2.id, demo3.id],
  );

  final groupCount = historyMessageCount * 2 ~/ 5;
  final remaining = historyMessageCount - groupCount;
  final baseSingle = remaining ~/ 3;
  final extra = remaining % 3;
  final singleConversations = [
    (conv12, [demo1.id, demo2.id]),
    (conv13, [demo1.id, demo3.id]),
    (conv23, [demo2.id, demo3.id]),
  ];

  var insertedTotal = 0;
  db.execute('BEGIN IMMEDIATE');
  try {
    var seedIndex = 0;
    final baseTime = now - historyMessageCount * 1000;
    insertedTotal += _seedMessages(
      db,
      convId: groupConvId,
      senderIds: [demo1.id, demo2.id, demo3.id],
      count: groupCount,
      baseTime: baseTime + seedIndex * 1000,
    );
    seedIndex += groupCount;
    for (var i = 0; i < singleConversations.length; i++) {
      final (convId, senders) = singleConversations[i];
      final count = baseSingle + (i < extra ? 1 : 0);
      insertedTotal += _seedMessages(
        db,
        convId: convId,
        senderIds: senders,
        count: count,
        baseTime: baseTime + seedIndex * 1000,
      );
      seedIndex += count;
    }
    db.execute('COMMIT');
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }

  return SeedResult(
    users: users,
    demo1Demo2ConversationId: conv12,
    groupConversationId: groupConvId,
    singleConversationIds: {
      'demo1-demo2': conv12,
      'demo1-demo3': conv13,
      'demo2-demo3': conv23,
    },
    historyMessageCount: historyMessageCount,
    insertedMessageCount: insertedTotal,
  );
}

/// 幂等复用/创建 seed 群聊（群主 demo1，成员 demo2/demo3）。
String _ensureSeedGroup(
  Database db, {
  required String ownerId,
  required List<String> memberIds,
}) {
  final existing = db.select(
    'SELECT id FROM conversations '
    "WHERE type = 'group' AND owner_id = ? AND name = ? ORDER BY created_at ASC LIMIT 1",
    [ownerId, _seedGroupName],
  );
  if (existing.isNotEmpty) {
    final groupId = existing.first['id'] as String;
    final now = DateTime.now().millisecondsSinceEpoch;
    var offset = 0;
    for (final memberId in memberIds) {
      offset += 1;
      db.execute(
        'INSERT OR IGNORE INTO conversation_members '
        '(conv_id, user_id, role, joined_at, last_read_seq) '
        "VALUES (?, ?, 'member', ?, 0)",
        [groupId, memberId, now + offset],
      );
    }
    return groupId;
  }

  final now = DateTime.now().millisecondsSinceEpoch;
  final convId = generateId('conv_');
  db.execute(
    'INSERT INTO conversations '
    '(id, type, name, avatar, owner_id, last_msg_at, created_at) '
    "VALUES (?, 'group', ?, NULL, ?, NULL, ?)",
    [convId, _seedGroupName, ownerId, now],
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
  return convId;
}

/// 向 [convId] 幂等写入 [count] 条 seed 历史消息（`clientMsgId` 形如 `seed_<convId>_<i>`）。
int _seedMessages(
  Database db, {
  required String convId,
  required List<String> senderIds,
  required int count,
  required int baseTime,
}) {
  if (count <= 0) return 0;
  var seq = db.select(
    'SELECT COALESCE(MAX(seq), 0) AS max_seq FROM messages WHERE conv_id = ?',
    [convId],
  ).first['max_seq'] as int;
  var inserted = 0;
  for (var i = 1; i <= count; i++) {
    final clientMsgId = 'seed_${convId}_$i';
    final exists = db.select(
      'SELECT 1 FROM messages WHERE client_msg_id = ? LIMIT 1',
      [clientMsgId],
    );
    if (exists.isNotEmpty) continue;
    seq += 1;
    final createdAt = baseTime + i * 1000;
    final senderId = senderIds[(i - 1) % senderIds.length];
    final content = '${_seedTexts[(i - 1) % _seedTexts.length]} #$i';
    db.execute(
      'INSERT INTO messages '
      '(id, conv_id, sender_id, seq, type, content, client_msg_id, created_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        generateId('msg_'),
        convId,
        senderId,
        seq,
        'text',
        content,
        clientMsgId,
        createdAt,
      ],
    );
    db.execute(
      'UPDATE conversations SET last_msg_at = ? WHERE id = ?',
      [createdAt, convId],
    );
    inserted += 1;
  }
  return inserted;
}
