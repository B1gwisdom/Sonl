import '../../core/network/api_client.dart';
import '../models/user.dart';

/// 账号仓储：注册与登录。
abstract interface class AuthRepository {
  Future<AuthSession> register({
    required String username,
    required String password,
    required String nickname,
  });

  Future<AuthSession> login({
    required String username,
    required String password,
  });
}

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._client);

  final ApiClient _client;

  @override
  Future<AuthSession> register({
    required String username,
    required String password,
    required String nickname,
  }) async {
    final data = await _client.post(
      '/auth/register',
      data: {
        'username': username,
        'password': password,
        'nickname': nickname,
      },
    );
    return AuthSession.fromJson((data as Map).cast<String, dynamic>());
  }

  @override
  Future<AuthSession> login({
    required String username,
    required String password,
  }) async {
    final data = await _client.post(
      '/auth/login',
      data: {'username': username, 'password': password},
    );
    return AuthSession.fromJson((data as Map).cast<String, dynamic>());
  }
}
