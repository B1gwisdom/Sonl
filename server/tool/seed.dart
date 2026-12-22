import 'dart:io';

import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/database.dart';
import 'package:sonl_server/db/seed.dart';

void main() {
  final config = ServerConfig.fromEnv();
  final rawCount = Platform.environment['SONL_SEED_MESSAGE_COUNT'];
  final parsedCount = int.tryParse(rawCount ?? '');
  final messageCount =
      (parsedCount != null && parsedCount > 0) ? parsedCount : 50;
  final db = openAppDatabase(config.dbPath);
  try {
    final result = seedDemoData(
      db,
      config,
      historyMessageCount: messageCount,
    );
    print('Seed 完成：${config.dbPath}');
    print('演示账号（口令均为 123456）：');
    for (final entry in result.users.entries) {
      print('  ${entry.key}  ${entry.value.id}  ${entry.value.nickname}');
    }
    print('demo1 ↔ demo2 单聊会话：${result.demo1Demo2ConversationId}');
    print('三人群聊会话：${result.groupConversationId}');
    print(
      '历史消息总数：${result.historyMessageCount} 条'
      '（本次新增 ${result.insertedMessageCount} 条；'
      '可通过 SONL_SEED_MESSAGE_COUNT 扩容）',
    );
  } finally {
    db.close();
  }
}
