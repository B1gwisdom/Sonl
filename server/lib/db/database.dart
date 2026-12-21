import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'schema.dart';

/// 打开 SQLite 连接并保证表结构就绪。
/// [path] 可为 `:memory:`（测试）或文件路径（运行期 `data/sonl.db`）。
Database openAppDatabase(String path) {
  if (path != ':memory:') {
    final file = File(path);
    final dir = file.parent;
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
  }
  final db = sqlite3.open(path);
  if (path != ':memory:') {
    db.execute('PRAGMA journal_mode = WAL');
  }
  db.execute('PRAGMA busy_timeout = 5000');
  initSchema(db);
  return db;
}
