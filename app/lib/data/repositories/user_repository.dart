import '../../core/network/api_client.dart';
import '../models/user.dart';

/// 用户仓储：当前用户资料与用户搜索。
abstract interface class UserRepository {
  Future<User> getMe();

  Future<User> updateMe({String? nickname, String? avatar, String? bio});

  Future<List<UserSearchItem>> searchUsers(String query);
}

class ApiUserRepository implements UserRepository {
  ApiUserRepository(this._client);

  final ApiClient _client;

  @override
  Future<User> getMe() async {
    final data = await _client.get('/me');
    return User.fromJson((data as Map).cast<String, dynamic>());
  }

  @override
  Future<User> updateMe({String? nickname, String? avatar, String? bio}) async {
    final payload = <String, dynamic>{
      'nickname': ?nickname,
      'avatar': ?avatar,
      'bio': ?bio,
    };
    final data = await _client.patch('/me', data: payload);
    return User.fromJson((data as Map).cast<String, dynamic>());
  }

  @override
  Future<List<UserSearchItem>> searchUsers(String query) async {
    final data = await _client.get(
      '/users/search',
      query: {'q': query.trim()},
    );
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(UserSearchItem.fromJson)
        .toList(growable: false);
  }
}
