/// 对外返回的用户模型（绝不包含 password_hash / salt）。
class User {
  const User({
    required this.id,
    required this.username,
    required this.nickname,
    this.avatar,
    this.bio,
    required this.createdAt,
    this.lastSeenAt,
    this.online = false,
  });

  factory User.fromRow(Map<String, Object?> row, {bool online = false}) {
    return User(
      id: row['id'] as String,
      username: row['username'] as String,
      nickname: row['nickname'] as String,
      avatar: row['avatar'] as String?,
      bio: row['bio'] as String?,
      createdAt: row['created_at'] as int,
      lastSeenAt: row['last_seen_at'] as int?,
      online: online,
    );
  }

  final String id;
  final String username;
  final String nickname;
  final String? avatar;
  final String? bio;
  final int createdAt;
  final int? lastSeenAt;
  final bool online;

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'nickname': nickname,
        'avatar': avatar,
        'bio': bio,
        'online': online,
        'lastSeenAt': lastSeenAt,
        'createdAt': createdAt,
      };
}
