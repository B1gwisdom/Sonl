import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'package:sonl_server/app.dart';
import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/database.dart';
import 'package:sonl_server/db/schema.dart';

void main() {
  group('A0 服务端骨架', () {
    test('GET /api/health 返回 200 与统一信封', () async {
      final db = sqlite3.openInMemory();
      addTearDown(db.close);
      initSchema(db);
      final app = SonlApp(config: const ServerConfig(), db: db);

      final response = await app.handler(
        Request('GET', Uri.parse('http://localhost:8080/api/health')),
      );

      expect(response.statusCode, 200);
      expect(response.headers['content-type'], contains('application/json'));
      final body =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      expect(data['status'], 'ok');
      expect(data['version'], '1.0.0');
      expect(data['time'], isA<int>());
    });

    test('建表脚本可重复执行且表齐全', () async {
      final db = sqlite3.openInMemory();
      addTearDown(db.close);

      expect(() => initSchema(db), returnsNormally);
      expect(() => initSchema(db), returnsNormally);

      final rows = db.select(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'",
      );
      final names = rows.map((row) => row['name'] as String).toSet();
      expect(
        names,
        containsAll({
          'users',
          'friend_requests',
          'friendships',
          'conversations',
          'conversation_members',
          'messages',
        }),
      );
    });

    test('openAppDatabase 支持内存库并自动建表', () {
      final db = openAppDatabase(':memory:');
      addTearDown(db.close);
      final rows = db.select(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='users'");
      expect(rows, isNotEmpty);
    });

    test('未知路径返回 404 JSON 错误信封', () async {
      final db = sqlite3.openInMemory();
      addTearDown(db.close);
      final app = SonlApp(config: const ServerConfig(), db: db);

      final response = await app.handler(
        Request('GET', Uri.parse('http://localhost:8080/api/nope')),
      );

      expect(response.statusCode, 404);
      final body =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['code'], 'NOT_FOUND');
    });
  });
}
