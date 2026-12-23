import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

/// Sonl 客户端本地 SQLite 数据库（D 独占）。
///
/// 表结构与 `docs/protocol.md` §6 对齐；客户端额外增加 status / sync_state。
/// 数据库文件不入库，卸载应用或清除数据后可自动重建。
class AppDatabase {
  AppDatabase({
    this.databaseFactory,
    this.databaseName = 'sonl_local.db',
    this.databasePath,
  });

  static final AppDatabase instance = AppDatabase();

  final sqflite.DatabaseFactory? databaseFactory;
  final String databaseName;

  /// 测试或特殊环境可直接指定数据库绝对路径；为空时使用应用文档目录。
  final String? databasePath;
  sqflite.Database? _database;

  static const int schemaVersion = 1;

  Future<sqflite.Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) return existing;
    _database = await _open();
    return _database!;
  }

  Future<sqflite.Database> _open() async {
    final factory = databaseFactory ?? sqflite.databaseFactory;
    final explicitPath = databasePath;
    final String path;
    if (explicitPath != null && explicitPath.isNotEmpty) {
      path = explicitPath;
    } else {
      final dir = await getApplicationDocumentsDirectory();
      path = p.join(dir.path, databaseName);
    }
    return factory.openDatabase(
      path,
      options: sqflite.OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  Future<void> _onCreate(sqflite.Database db, int version) async {
    final batch = db.batch();
    batch.execute('''
      CREATE TABLE IF NOT EXISTS messages_local (
        client_msg_id TEXT PRIMARY KEY,
        id TEXT,
        conv_id TEXT NOT NULL,
        sender_id TEXT NOT NULL,
        seq INTEGER NOT NULL DEFAULT 0,
        type TEXT NOT NULL DEFAULT 'text',
        content TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'sending',
        sync_state INTEGER NOT NULL DEFAULT 0
      )
    ''');
    batch.execute('''
      CREATE TABLE IF NOT EXISTS conversations_local (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL DEFAULT 'single',
        name TEXT,
        avatar TEXT,
        owner_id TEXT,
        last_msg_at INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        last_seq INTEGER NOT NULL DEFAULT 0,
        unread INTEGER NOT NULL DEFAULT 0,
        last_msg_preview TEXT,
        sync_state INTEGER NOT NULL DEFAULT 0
      )
    ''');
    batch.execute('''
      CREATE TABLE IF NOT EXISTS contacts_local (
        id TEXT PRIMARY KEY,
        username TEXT NOT NULL,
        nickname TEXT NOT NULL,
        avatar TEXT,
        bio TEXT,
        is_friend INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
    batch.execute('''
      CREATE INDEX IF NOT EXISTS idx_messages_local_conv_seq
        ON messages_local(conv_id, seq)
    ''');
    batch.execute('''
      CREATE INDEX IF NOT EXISTS idx_messages_local_created
        ON messages_local(created_at DESC)
    ''');
    batch.execute('''
      CREATE INDEX IF NOT EXISTS idx_messages_local_sender
        ON messages_local(sender_id)
    ''');
    batch.execute('''
      CREATE INDEX IF NOT EXISTS idx_conversations_local_last
        ON conversations_local(last_msg_at DESC)
    ''');
    batch.execute('''
      CREATE INDEX IF NOT EXISTS idx_contacts_local_name
        ON contacts_local(username, nickname)
    ''');
    await batch.commit(noResult: true);
  }

  Future<void> _onUpgrade(
    sqflite.Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // 目前只有 v1；后续字段变更在这里按版本递增执行幂等 ALTER。
    if (oldVersion < 1) return;
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
