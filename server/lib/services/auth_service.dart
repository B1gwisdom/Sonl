import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:sqlite3/sqlite3.dart';

import '../config.dart';
import '../http/api_exception.dart';
import '../models/user.dart';
import '../utils/ids.dart';
import 'password_hasher.dart';

bool _alwaysOffline(String _) => false;

class AuthResult {
  const AuthResult({required this.token, required this.user});

  final String token;
  final User user;

  Map<String, dynamic> toJson() => {'token': token, 'user': user.toJson()};
}

/// 账号体系：校验、口令加盐哈希、JWT 签发/校验、资料读写。
class AuthService {
  AuthService({
    required this.db,
    required this.config,
    this.isOnline = _alwaysOffline,
  });

  final Database db;
  final ServerConfig config;
  final bool Function(String userId) isOnline;

  static final RegExp _usernamePattern = RegExp(r'^[a-zA-Z0-9_]{3,20}$');

  AuthResult register({
    required Object? username,
    required Object? password,
    required Object? nickname,
  }) {
    final cleanUsername = _validateUsername(username);
    final cleanPassword = _validatePassword(password);
    final cleanNickname = _validateNickname(nickname);

    final existing = db.select(
      'SELECT id FROM users WHERE lower(username) = lower(?)',
      [cleanUsername],
    );
    if (existing.isNotEmpty) {
      throw ApiException('USER_EXISTS', '用户名已被占用', status: 409);
    }

    final salt = PasswordHasher.generateSalt();
    final passwordHash = PasswordHasher.hash(cleanPassword, salt);
    final id = generateId('usr_');
    final now = DateTime.now().millisecondsSinceEpoch;

    try {
      db.execute(
        'INSERT INTO users (id, username, password_hash, salt, nickname, avatar, bio, created_at, last_seen_at) '
        'VALUES (?, ?, ?, ?, ?, NULL, NULL, ?, NULL)',
        [id, cleanUsername, passwordHash, salt, cleanNickname, now],
      );
    } on SqliteException catch (error) {
      if (error.message.contains('UNIQUE')) {
        throw ApiException('USER_EXISTS', '用户名已被占用', status: 409);
      }
      rethrow;
    }

    final user = getUserById(id)!;
    return AuthResult(token: _issueToken(user), user: user);
  }

  AuthResult login({required Object? username, required Object? password}) {
    if (username is! String || username.trim().isEmpty) {
      throw ApiException.validation('请输入用户名');
    }
    if (password is! String || password.isEmpty) {
      throw ApiException.validation('请输入密码');
    }
    final rows = db.select(
      'SELECT id, username, password_hash, salt FROM users WHERE lower(username) = lower(?)',
      [username.trim()],
    );
    if (rows.isEmpty) {
      throw ApiException(
        'AUTH_BAD_CREDENTIAL',
        '账号或密码错误',
        status: 401,
      );
    }
    final row = rows.first;
    final matches = PasswordHasher.verify(
      password,
      row['salt'] as String,
      row['password_hash'] as String,
    );
    if (!matches) {
      throw ApiException(
        'AUTH_BAD_CREDENTIAL',
        '账号或密码错误',
        status: 401,
      );
    }
    final user = getUserById(row['id'] as String)!;
    return AuthResult(token: _issueToken(user), user: user);
  }

  User? getUserById(String userId) {
    final rows = db.select(
      'SELECT id, username, nickname, avatar, bio, created_at, last_seen_at '
      'FROM users WHERE id = ?',
      [userId],
    );
    if (rows.isEmpty) return null;
    final row = Map<String, Object?>.from(rows.first);
    return User.fromRow(row, online: isOnline(userId));
  }

  User updateProfile(String userId, Map<String, dynamic> fields) {
    final updates = <String>[];
    final args = <Object?>[];

    if (fields.containsKey('nickname')) {
      final nickname = _validateNickname(fields['nickname']);
      updates.add('nickname = ?');
      args.add(nickname);
    }
    if (fields.containsKey('avatar')) {
      final avatar = _validateAvatar(fields['avatar']);
      updates.add('avatar = ?');
      args.add(avatar);
    }
    if (fields.containsKey('bio')) {
      final bio = _validateBio(fields['bio']);
      updates.add('bio = ?');
      args.add(bio);
    }
    if (updates.isEmpty) {
      throw ApiException.validation('至少提供一个可修改字段（nickname / avatar / bio）');
    }

    args.add(userId);
    final changed = db.select('SELECT id FROM users WHERE id = ?', [userId]);
    if (changed.isEmpty) {
      throw ApiException.authInvalid();
    }
    db.execute('UPDATE users SET ${updates.join(', ')} WHERE id = ?', args);
    return getUserById(userId)!;
  }

  /// 校验 `Authorization` 头中的 Token 并返回当前用户；失败抛 AUTH_INVALID。
  User authenticate(String token) {
    if (token.isEmpty) {
      throw ApiException.authInvalid();
    }
    try {
      final jwt = JWT.verify(token, SecretKey(config.jwtSecret));
      final payload = jwt.payload;
      if (payload is! Map) {
        throw ApiException.authInvalid();
      }
      final subject = payload['sub'];
      if (subject is! String || subject.isEmpty) {
        throw ApiException.authInvalid();
      }
      final user = getUserById(subject);
      if (user == null) {
        throw ApiException.authInvalid();
      }
      return user;
    } on ApiException {
      rethrow;
    } on JWTException {
      throw ApiException.authInvalid();
    } catch (_) {
      throw ApiException.authInvalid();
    }
  }

  String _issueToken(User user) {
    final now = DateTime.now();
    final issuedAt = now.millisecondsSinceEpoch ~/ 1000;
    final expiresAt = now.add(config.jwtTtl).millisecondsSinceEpoch ~/ 1000;
    final jwt = JWT({
      'sub': user.id,
      'username': user.username,
      'iat': issuedAt,
      'exp': expiresAt,
    });
    return jwt.sign(
      SecretKey(config.jwtSecret),
      algorithm: JWTAlgorithm.HS256,
    );
  }

  String _validateUsername(Object? value) {
    if (value is! String) {
      throw ApiException.validation('用户名必须是字符串');
    }
    final username = value.trim();
    if (!_usernamePattern.hasMatch(username)) {
      throw ApiException.validation('用户名需为 3–20 位字母、数字或下划线');
    }
    return username;
  }

  String _validatePassword(Object? value) {
    if (value is! String) {
      throw ApiException.validation('密码必须是字符串');
    }
    if (value.length < 6 || value.length > 64) {
      throw ApiException.validation('密码长度需为 6–64 位');
    }
    return value;
  }

  String _validateNickname(Object? value) {
    if (value is! String) {
      throw ApiException.validation('昵称必须是字符串');
    }
    final nickname = value.trim();
    final length = nickname.runes.length;
    if (length < 1 || length > 20) {
      throw ApiException.validation('昵称长度需为 1–20 个字符');
    }
    return nickname;
  }

  String? _validateAvatar(Object? value) {
    if (value == null) return null;
    if (value is! String) {
      throw ApiException.validation('头像必须是字符串或 null');
    }
    final avatar = value.trim();
    if (avatar.isEmpty) return null;
    if (avatar.length > 255) {
      throw ApiException.validation('头像地址过长（最多 255 字符）');
    }
    return avatar;
  }

  String? _validateBio(Object? value) {
    if (value == null) return null;
    if (value is! String) {
      throw ApiException.validation('个性签名必须是字符串或 null');
    }
    final bio = value.trim();
    if (bio.isEmpty) return null;
    if (bio.runes.length > 100) {
      throw ApiException.validation('个性签名最多 100 个字符');
    }
    return bio;
  }
}
