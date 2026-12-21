import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/database.dart';
import 'package:sonl_server/db/seed.dart';

void main() {
  final config = ServerConfig.fromEnv();
  final db = openAppDatabase(config.dbPath);
  try {
    final result = seedDemoData(db, config);
    print('Seed 完成：${config.dbPath}');
    print('演示账号（口令均为 123456）：');
    for (final entry in result.users.entries) {
      print('  ${entry.key}  ${entry.value.id}  ${entry.value.nickname}');
    }
    print('demo1 ↔ demo2 单聊会话：${result.demo1Demo2ConversationId}');
  } finally {
    db.close();
  }
}
