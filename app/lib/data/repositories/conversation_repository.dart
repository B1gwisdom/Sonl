import '../../core/network/api_client.dart';
import '../models/conversation.dart';
import '../models/message.dart';

/// 会话/群聊/消息 REST 仓储（对应协议 §3.5）。
abstract interface class ConversationRepository {
  Future<List<Conversation>> listConversations();

  Future<List<Conversation>> listGroups();

  Future<Conversation> createSingleConversation(String peerId);

  Future<Conversation> createGroupConversation({
    required String name,
    required List<String> memberIds,
  });

  Future<List<Message>> listMessages(
    String convId, {
    int? beforeSeq,
    int? afterSeq,
    int limit = 30,
  });

  Future<Conversation> addMembers(String convId, List<String> userIds);

  Future<void> removeMember(String convId, String userId);

  Future<void> markRead(String convId, int seq);
}

class ApiConversationRepository implements ConversationRepository {
  ApiConversationRepository(this._client);

  final ApiClient _client;

  List<Conversation> _parseConversations(Object? data) {
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Conversation.fromJson)
        .toList(growable: false);
  }

  @override
  Future<List<Conversation>> listConversations() async {
    final data = await _client.get('/conversations');
    return _parseConversations(data);
  }

  @override
  Future<List<Conversation>> listGroups() async {
    final data = await _client.get('/groups');
    return _parseConversations(data);
  }

  @override
  Future<Conversation> createSingleConversation(String peerId) async {
    final data = await _client.post(
      '/conversations',
      data: {
        'type': 'single',
        'memberIds': [peerId],
      },
    );
    return Conversation.fromJson((data as Map).cast<String, dynamic>());
  }

  @override
  Future<Conversation> createGroupConversation({
    required String name,
    required List<String> memberIds,
  }) async {
    final data = await _client.post(
      '/conversations',
      data: {
        'type': 'group',
        'name': name,
        'memberIds': memberIds,
      },
    );
    return Conversation.fromJson((data as Map).cast<String, dynamic>());
  }

  @override
  Future<List<Message>> listMessages(
    String convId, {
    int? beforeSeq,
    int? afterSeq,
    int limit = 30,
  }) async {
    final data = await _client.get(
      '/conversations/$convId/messages',
      query: {
        if (beforeSeq != null) 'beforeSeq': '$beforeSeq',
        if (afterSeq != null) 'afterSeq': '$afterSeq',
        'limit': '$limit',
      },
    );
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Message.fromJson)
        .toList(growable: false);
  }

  @override
  Future<Conversation> addMembers(String convId, List<String> userIds) async {
    final data = await _client.post(
      '/conversations/$convId/members',
      data: {'userIds': userIds},
    );
    return Conversation.fromJson((data as Map).cast<String, dynamic>());
  }

  @override
  Future<void> removeMember(String convId, String userId) async {
    await _client.delete('/conversations/$convId/members/$userId');
  }

  @override
  Future<void> markRead(String convId, int seq) async {
    await _client.post(
      '/conversations/$convId/read',
      data: {'seq': seq},
    );
  }
}
