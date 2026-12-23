import 'package:shared_preferences/shared_preferences.dart';

/// 登录 Token 的持久化抽象，便于测试时替换为内存实现。
abstract interface class TokenStore {
  String? get token;
  Future<void> load();
  Future<void> save(String token);
  Future<void> clear();
}

/// 生产实现：Token 保存在 SharedPreferences，杀进程重开后仍可读取。
class SharedPreferencesTokenStore implements TokenStore {
  static const String _tokenKey = 'sonl_auth_token';

  String? _token;

  @override
  String? get token => _token;

  @override
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
  }

  @override
  Future<void> save(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  @override
  Future<void> clear() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }
}

/// 测试与本地演示使用的内存实现。
class InMemoryTokenStore implements TokenStore {
  InMemoryTokenStore([this._token]);

  String? _token;

  @override
  String? get token => _token;

  @override
  Future<void> load() async {}

  @override
  Future<void> save(String token) async => _token = token;

  @override
  Future<void> clear() async => _token = null;
}
