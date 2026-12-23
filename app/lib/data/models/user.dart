/// 协议 §2.1 User 模型（绝不包含口令字段）。
class User {
  const User({
    required this.id,
    required this.username,
    required this.nickname,
    this.avatar,
    this.bio,
    this.online = false,
    this.lastSeenAt,
    required this.createdAt,
  });

  final String id;
  final String username;
  final String nickname;
  final String? avatar;
  final String? bio;
  final bool online;
  final int? lastSeenAt;
  final int createdAt;

  String get displayName => nickname.trim().isEmpty ? username : nickname;

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] as String? ?? '',
      username: json['username'] as String? ?? '',
      nickname: json['nickname'] as String? ?? '',
      avatar: json['avatar'] as String?,
      bio: json['bio'] as String?,
      online: json['online'] as bool? ?? false,
      lastSeenAt: (json['lastSeenAt'] as num?)?.toInt(),
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }

  User copyWith({
    String? nickname,
    String? avatar,
    String? bio,
    bool? online,
    int? lastSeenAt,
  }) {
    return User(
      id: id,
      username: username,
      nickname: nickname ?? this.nickname,
      avatar: avatar ?? this.avatar,
      bio: bio ?? this.bio,
      online: online ?? this.online,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      createdAt: createdAt,
    );
  }
}

/// 用户搜索结果项：User 全部字段 + isFriend。
class UserSearchItem {
  const UserSearchItem({required this.user, required this.isFriend});

  final User user;
  final bool isFriend;

  factory UserSearchItem.fromJson(Map<String, dynamic> json) {
    return UserSearchItem(
      user: User.fromJson(json),
      isFriend: json['isFriend'] as bool? ?? false,
    );
  }
}

/// 登录/注册成功返回的会话信息。
class AuthSession {
  const AuthSession({required this.token, required this.user});

  final String token;
  final User user;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      token: json['token'] as String? ?? '',
      user: User.fromJson(
        (json['user'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
    );
  }
}
