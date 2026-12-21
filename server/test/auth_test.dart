import 'dart:convert';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'package:sonl_server/app.dart';
import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/schema.dart';

void main() {
  const config = ServerConfig(
    dbPath: ':memory:',
    jwtSecret: 'test-secret',
    jwtTtl: Duration(days: 7),
  );

  late Database db;
  late SonlApp app;

  setUp(() {
    db = sqlite3.openInMemory();
    initSchema(db);
    app = SonlApp(config: config, db: db);
  });

  tearDown(() {
    db.close();
  });

  Future<(int, Map<String, dynamic>)> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final headers = <String, String>{
      if (body != null) 'content-type': 'application/json',
      if (token != null) 'authorization': 'Bearer $token',
    };
    final response = await app.handler(
      Request(
        method,
        Uri.parse('http://localhost:8080$path'),
        headers: headers,
        body: body == null ? null : jsonEncode(body),
      ),
    );
    final decoded = jsonDecode(await response.readAsString());
    return (response.statusCode, decoded as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> registerDemo({
    String username = 'demo1',
    String password = '123456',
    String nickname = '云朵一号',
  }) async {
    final (status, body) = await call(
      'POST',
      '/api/auth/register',
      body: {
        'username': username,
        'password': password,
        'nickname': nickname,
      },
    );
    expect(status, 200, reason: jsonEncode(body));
    return body['data'] as Map<String, dynamic>;
  }

  group('A1 注册', () {
    test('注册成功返回 token 与 user，且不泄露口令', () async {
      final data = await registerDemo();
      final token = data['token'] as String;
      final user = data['user'] as Map<String, dynamic>;
      expect(token.split('.').length, 3);
      expect(user['id'], startsWith('usr_'));
      expect(user['username'], 'demo1');
      expect(user['nickname'], '云朵一号');
      expect(user['avatar'], isNull);
      expect(user['bio'], isNull);
      expect(user['online'], false);
      expect(user['createdAt'], isA<int>());
      expect(user.containsKey('password'), isFalse);
      expect(user.containsKey('password_hash'), isFalse);
      expect(user.containsKey('salt'), isFalse);
    });

    test('users 表存的是加盐哈希而非明文', () async {
      await registerDemo();
      final row =
          db.select('SELECT * FROM users WHERE username = ?', ['demo1']).first;
      expect(row['password_hash'], isNot('123456'));
      expect((row['password_hash'] as String).length, 64);
      expect((row['salt'] as String).length, 32);
      expect(row['password_hash'], isNot(row['salt']));
    });

    test('重名注册返回 409 USER_EXISTS（不区分大小写）', () async {
      await registerDemo();
      final (status, body) = await call(
        'POST',
        '/api/auth/register',
        body: {'username': 'DEMO1', 'password': '654321', 'nickname': '另一个'},
      );
      expect(status, 409);
      expect(body['code'], 'USER_EXISTS');
    });

    test('非法参数返回 400 VALIDATION_ERROR', () async {
      final cases = <Map<String, dynamic>>[
        {'username': 'ab', 'password': '123456', 'nickname': '短名'},
        {'username': 'bad name', 'password': '123456', 'nickname': '空格'},
        {'username': 'demo1', 'password': '12345', 'nickname': '短密码'},
        {'username': 'demo1', 'password': '123456', 'nickname': '   '},
        {
          'username': 'demo1',
          'password': '123456',
          'nickname': '一二三四五六七八九十一二三四五六七八九十一'
        },
        {'username': 'demo1', 'password': 123456, 'nickname': '类型错'},
      ];
      for (final body in cases) {
        final (status, res) =
            await call('POST', '/api/auth/register', body: body);
        expect(status, 400, reason: 'case=$body');
        expect(res['code'], 'VALIDATION_ERROR');
      }
    });
  });

  group('A1 登录与 JWT', () {
    test('正确口令登录成功，Token 有效期 7 天', () async {
      await registerDemo();
      final (status, body) = await call(
        'POST',
        '/api/auth/login',
        body: {'username': 'demo1', 'password': '123456'},
      );
      expect(status, 200);
      final data = body['data'] as Map<String, dynamic>;
      final token = data['token'] as String;
      final jwt = JWT.decode(token);
      final payload = jwt.payload as Map<String, dynamic>;
      expect(payload['sub'], (data['user'] as Map<String, dynamic>)['id']);
      expect(payload['exp'] - payload['iat'], Duration(days: 7).inSeconds);
    });

    test('错误口令与不存在账号返回 401 AUTH_BAD_CREDENTIAL', () async {
      await registerDemo();
      final wrong = await call(
        'POST',
        '/api/auth/login',
        body: {'username': 'demo1', 'password': 'wrong-pass'},
      );
      expect(wrong.$1, 401);
      expect(wrong.$2['code'], 'AUTH_BAD_CREDENTIAL');

      final missing = await call(
        'POST',
        '/api/auth/login',
        body: {'username': 'nobody', 'password': '123456'},
      );
      expect(missing.$1, 401);
      expect(missing.$2['code'], 'AUTH_BAD_CREDENTIAL');
    });

    test('缺少字段登录返回 400 VALIDATION_ERROR', () async {
      final (status, body) = await call(
        'POST',
        '/api/auth/login',
        body: {'username': 'demo1'},
      );
      expect(status, 400);
      expect(body['code'], 'VALIDATION_ERROR');
    });
  });

  group('A1 /api/me', () {
    test('无 Token / 非法 Token 返回 401 AUTH_INVALID', () async {
      final noToken = await call('GET', '/api/me');
      expect(noToken.$1, 401);
      expect(noToken.$2['code'], 'AUTH_INVALID');

      final badToken = await call('GET', '/api/me', token: 'not-a-jwt');
      expect(badToken.$1, 401);
      expect(badToken.$2['code'], 'AUTH_INVALID');
    });

    test('带 Token 获取 / 修改个人资料', () async {
      final data = await registerDemo();
      final token = data['token'] as String;

      final me = await call('GET', '/api/me', token: token);
      expect(me.$1, 200);
      expect((me.$2['data'] as Map<String, dynamic>)['username'], 'demo1');

      final updated = await call(
        'PATCH',
        '/api/me',
        token: token,
        body: {'nickname': '新昵称', 'bio': '你好呀', 'avatar': 'avatar_02'},
      );
      expect(updated.$1, 200);
      final user = updated.$2['data'] as Map<String, dynamic>;
      expect(user['nickname'], '新昵称');
      expect(user['bio'], '你好呀');
      expect(user['avatar'], 'avatar_02');

      final cleared = await call(
        'PATCH',
        '/api/me',
        token: token,
        body: {'bio': null},
      );
      expect(cleared.$1, 200);
      expect((cleared.$2['data'] as Map<String, dynamic>)['bio'], isNull);

      final again = await call('GET', '/api/me', token: token);
      final persisted = again.$2['data'] as Map<String, dynamic>;
      expect(persisted['nickname'], '新昵称');
      expect(persisted['avatar'], 'avatar_02');
      expect(persisted['bio'], isNull);
    });

    test('PATCH /api/me 非法请求返回 400', () async {
      final data = await registerDemo();
      final token = data['token'] as String;

      for (final body in <Map<String, dynamic>>[
        {},
        {'unknown': 'x'},
        {'nickname': ''},
        {'nickname': 123},
        {'bio': 'a' * 101},
        {'avatar': 'a' * 256},
      ]) {
        final (status, res) = await call(
          'PATCH',
          '/api/me',
          token: token,
          body: body,
        );
        expect(status, 400, reason: 'body=$body');
        expect(res['code'], 'VALIDATION_ERROR');
      }
    });

    test('请求体不是 JSON 对象返回 400 统一信封', () async {
      final response = await app.handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/auth/login'),
          headers: {'content-type': 'application/json'},
          body: '[1,2,3]',
        ),
      );
      expect(response.statusCode, 400);
      final body =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['code'], 'VALIDATION_ERROR');
    });
  });
}
