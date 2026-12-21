import 'package:sqlite3/sqlite3.dart';

/// 冻结的表结构与索引（见 docs/protocol.md 第 6 节）。
/// 所有语句都必须可重复执行（IF NOT EXISTS）。
const List<String> kSchemaStatements = [
  '''
CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  username TEXT UNIQUE NOT NULL,
  password_hash TEXT NOT NULL,
  salt TEXT NOT NULL,
  nickname TEXT NOT NULL,
  avatar TEXT,
  bio TEXT,
  created_at INTEGER NOT NULL,
  last_seen_at INTEGER
)
''',
  '''
CREATE TABLE IF NOT EXISTS friend_requests (
  id TEXT PRIMARY KEY,
  from_id TEXT NOT NULL,
  to_id TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  message TEXT,
  created_at INTEGER NOT NULL
)
''',
  '''
CREATE TABLE IF NOT EXISTS friendships (
  user_id TEXT NOT NULL,
  friend_id TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, friend_id)
)
''',
  '''
CREATE TABLE IF NOT EXISTS conversations (
  id TEXT PRIMARY KEY,
  type TEXT NOT NULL,
  name TEXT,
  avatar TEXT,
  owner_id TEXT,
  last_msg_at INTEGER,
  created_at INTEGER NOT NULL
)
''',
  '''
CREATE TABLE IF NOT EXISTS conversation_members (
  conv_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'member',
  joined_at INTEGER NOT NULL,
  last_read_seq INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (conv_id, user_id)
)
''',
  '''
CREATE TABLE IF NOT EXISTS messages (
  id TEXT PRIMARY KEY,
  conv_id TEXT NOT NULL,
  sender_id TEXT NOT NULL,
  seq INTEGER NOT NULL,
  type TEXT NOT NULL DEFAULT 'text',
  content TEXT NOT NULL,
  client_msg_id TEXT UNIQUE,
  created_at INTEGER NOT NULL
)
''',
  'CREATE INDEX IF NOT EXISTS idx_messages_conv_seq ON messages(conv_id, seq)',
  'CREATE INDEX IF NOT EXISTS idx_messages_conv_created ON messages(conv_id, created_at)',
  'CREATE INDEX IF NOT EXISTS idx_members_user ON conversation_members(user_id)',
  'CREATE INDEX IF NOT EXISTS idx_friend_requests_to_status ON friend_requests(to_id, status)',
  'CREATE INDEX IF NOT EXISTS idx_friend_requests_from_status ON friend_requests(from_id, status)',
];

/// 幂等建表：启动时调用，可重复执行不报错。
void initSchema(Database db) {
  db.execute('BEGIN');
  try {
    for (final sql in kSchemaStatements) {
      db.execute(sql);
    }
    db.execute('COMMIT');
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}
