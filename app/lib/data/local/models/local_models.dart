/// D 部分本地数据库使用的轻量模型。
///
/// 字段与 `docs/protocol.md` 冻结的 Message / Conversation 对齐，
/// 额外增加本地发送状态与同步标记。放在 local/ 下，避免占用 B 的 data/models/。

class LocalMessage {
  const LocalMessage({
    required this.clientMsgId,
    required this.convId,
    required this.senderId,
    required this.content,
    required this.createdAt,
    this.id,
    this.seq = 0,
    this.type = 'text',
    this.status = 'sending',
    this.syncState = 0,
  });

  final String clientMsgId;
  final String? id;
  final String convId;
  final String senderId;
  final int seq;
  final String type;
  final String content;
  final int createdAt;
  final String status;
  final int syncState;

  bool get isSent => status == 'sent';
  bool get isFailed => status == 'failed';
  bool get isSending => status == 'sending';

  LocalMessage copyWith({
    String? id,
    int? seq,
    String? type,
    String? content,
    int? createdAt,
    String? status,
    int? syncState,
  }) {
    return LocalMessage(
      clientMsgId: clientMsgId,
      convId: convId,
      senderId: senderId,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      id: id ?? this.id,
      seq: seq ?? this.seq,
      type: type ?? this.type,
      status: status ?? this.status,
      syncState: syncState ?? this.syncState,
    );
  }

  Map<String, Object?> toMap() => {
    'client_msg_id': clientMsgId,
    'id': id,
    'conv_id': convId,
    'sender_id': senderId,
    'seq': seq,
    'type': type,
    'content': content,
    'created_at': createdAt,
    'status': status,
    'sync_state': syncState,
  };

  factory LocalMessage.fromMap(Map<String, Object?> map) => LocalMessage(
    clientMsgId: map['client_msg_id'] as String,
    id: map['id'] as String?,
    convId: map['conv_id'] as String,
    senderId: map['sender_id'] as String,
    seq: (map['seq'] as int?) ?? 0,
    type: (map['type'] as String?) ?? 'text',
    content: (map['content'] as String?) ?? '',
    createdAt: (map['created_at'] as int?) ?? 0,
    status: (map['status'] as String?) ?? 'sending',
    syncState: (map['sync_state'] as int?) ?? 0,
  );
}

class LocalConversation {
  const LocalConversation({
    required this.id,
    required this.type,
    required this.createdAt,
    this.name,
    this.avatar,
    this.ownerId,
    this.lastMsgAt = 0,
    this.lastSeq = 0,
    this.unread = 0,
    this.lastMsgPreview,
  });

  final String id;
  final String type;
  final String? name;
  final String? avatar;
  final String? ownerId;
  final int lastMsgAt;
  final int createdAt;
  final int lastSeq;
  final int unread;
  final String? lastMsgPreview;

  bool get isGroup => type == 'group';

  Map<String, Object?> toMap() => {
    'id': id,
    'type': type,
    'name': name,
    'avatar': avatar,
    'owner_id': ownerId,
    'last_msg_at': lastMsgAt,
    'created_at': createdAt,
    'last_seq': lastSeq,
    'unread': unread,
    'last_msg_preview': lastMsgPreview,
  };

  factory LocalConversation.fromMap(Map<String, Object?> map) =>
      LocalConversation(
        id: map['id'] as String,
        type: (map['type'] as String?) ?? 'single',
        name: map['name'] as String?,
        avatar: map['avatar'] as String?,
        ownerId: map['owner_id'] as String?,
        lastMsgAt: (map['last_msg_at'] as int?) ?? 0,
        createdAt: (map['created_at'] as int?) ?? 0,
        lastSeq: (map['last_seq'] as int?) ?? 0,
        unread: (map['unread'] as int?) ?? 0,
        lastMsgPreview: map['last_msg_preview'] as String?,
      );
}

class LocalContact {
  const LocalContact({
    required this.id,
    required this.username,
    required this.nickname,
    this.avatar,
    this.bio,
    this.isFriend = false,
    this.updatedAt = 0,
  });

  final String id;
  final String username;
  final String nickname;
  final String? avatar;
  final String? bio;
  final bool isFriend;
  final int updatedAt;

  Map<String, Object?> toMap() => {
    'id': id,
    'username': username,
    'nickname': nickname,
    'avatar': avatar,
    'bio': bio,
    'is_friend': isFriend ? 1 : 0,
    'updated_at': updatedAt,
  };

  factory LocalContact.fromMap(Map<String, Object?> map) => LocalContact(
    id: map['id'] as String,
    username: (map['username'] as String?) ?? '',
    nickname: (map['nickname'] as String?) ?? '',
    avatar: map['avatar'] as String?,
    bio: map['bio'] as String?,
    isFriend: (map['is_friend'] as int?) == 1,
    updatedAt: (map['updated_at'] as int?) ?? 0,
  );
}

enum SearchHitKind { message, contact, group }

class SearchHit {
  const SearchHit({
    required this.kind,
    required this.title,
    this.snippet,
    this.convId,
    this.messageId,
    this.refId,
    this.createdAt = 0,
  });

  final SearchHitKind kind;
  final String title;
  final String? snippet;
  final String? convId;
  final String? messageId;
  final String? refId;
  final int createdAt;

  String get kindLabel => switch (kind) {
    SearchHitKind.message => '消息',
    SearchHitKind.contact => '联系人',
    SearchHitKind.group => '群聊',
  };
}
