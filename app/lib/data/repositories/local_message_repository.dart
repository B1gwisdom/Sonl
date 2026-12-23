import '../local/app_database.dart';
import '../local/dao/conversation_dao.dart';
import '../local/dao/message_dao.dart';
import '../local/dao/search_dao.dart';
import '../local/models/local_models.dart';

/// D 提供的本地消息仓储实现。
///
/// C 的聊天页通过该类读写本地库，不直接接触 SQL。
/// 类和方法名与 `docs/development.md` §4.2 的 MessageRepository 对齐，
/// 类型使用 D 本地模型，避免占用 B 的 data/models/ 目录。
class LocalMessageRepository {
  LocalMessageRepository({
    AppDatabase? database,
    MessageDao? messageDao,
    ConversationDao? conversationDao,
    SearchDao? searchDao,
  }) : _messageDao = messageDao ?? MessageDao(database),
       _conversationDao = conversationDao ?? ConversationDao(database),
       _searchDao = searchDao ?? SearchDao(database);

  final MessageDao _messageDao;
  final ConversationDao _conversationDao;
  final SearchDao _searchDao;

  Future<void> insertSending(LocalMessage msg) =>
      _messageDao.insertSending(msg);

  Future<void> markAcked(
    String clientMsgId, {
    required String id,
    required int seq,
    required int createdAt,
  }) => _messageDao.markAcked(
    clientMsgId,
    id: id,
    seq: seq,
    createdAt: createdAt,
  );

  Future<void> markFailed(String clientMsgId) =>
      _messageDao.markFailed(clientMsgId);

  Future<List<LocalMessage>> pageLocal(
    String convId, {
    int? beforeSeq,
    int limit = 30,
  }) => _messageDao.pageLocal(convId, beforeSeq: beforeSeq, limit: limit);

  Future<int> upsertFromServer(List<LocalMessage> msgs) =>
      _messageDao.upsertFromServer(msgs);

  Future<List<LocalMessage>> afterSeq(
    String convId,
    int seq, {
    int limit = 100,
  }) => _messageDao.afterSeq(convId, seq, limit: limit);

  Future<int> lastSeq(String convId) => _messageDao.lastSeq(convId);

  Future<List<SearchHit>> searchMessages(String keyword, {String? convId}) {
    if (convId != null) {
      return _searchDao.searchMessages(keyword, convId: convId);
    }
    return _searchDao.search(keyword);
  }

  Future<List<SearchHit>> searchAll(String keyword) =>
      _searchDao.search(keyword);

  Future<void> cacheContacts(List<LocalContact> contacts) =>
      _searchDao.upsertContacts(contacts);

  Future<void> upsertConversations(List<LocalConversation> conversations) =>
      _conversationDao.upsertAll(conversations);

  Future<List<LocalConversation>> listConversations({String? type}) =>
      _conversationDao.list(type: type);

  Future<void> clearUnread(String convId) =>
      _conversationDao.clearUnread(convId);

  Future<int> totalUnread() => _conversationDao.totalUnread();

  /// 自己发送的消息确认后更新会话预览与 lastSeq，不增加未读。
  Future<void> recordOutgoing({
    required String convId,
    required String preview,
    required int createdAt,
    required int seq,
  }) => _touchConversation(
    convId: convId,
    preview: preview,
    createdAt: createdAt,
    seq: seq,
    incrementUnread: false,
  );

  /// 收到他人消息后更新会话预览并累加未读。
  Future<void> recordIncoming({
    required String convId,
    required String preview,
    required int createdAt,
    required int seq,
  }) => _touchConversation(
    convId: convId,
    preview: preview,
    createdAt: createdAt,
    seq: seq,
    incrementUnread: true,
  );

  Future<void> _touchConversation({
    required String convId,
    required String preview,
    required int createdAt,
    required int seq,
    required bool incrementUnread,
  }) async {
    final existing = await _conversationDao.byId(convId);
    if (existing == null) {
      await _conversationDao.upsert(
        LocalConversation(
          id: convId,
          type: 'single',
          createdAt: createdAt,
          lastMsgAt: createdAt,
          lastSeq: seq,
          unread: incrementUnread ? 1 : 0,
          lastMsgPreview: preview,
        ),
      );
      return;
    }
    late final int nextSeq;
    if (seq > existing.lastSeq) {
      nextSeq = seq;
      await _conversationDao.updateLastMessage(
        convId: convId,
        preview: preview,
        lastMsgAt: createdAt,
        lastSeq: nextSeq,
      );
    } else if (seq == existing.lastSeq && seq > 0 && incrementUnread) {
      // 同一 seq 的重复推送不应重复累加未读，也不刷新预览。
      return;
    } else if (existing.lastSeq == 0 && existing.lastMsgPreview == null) {
      await _conversationDao.updateLastMessage(
        convId: convId,
        preview: preview,
        lastMsgAt: createdAt,
        lastSeq: existing.lastSeq,
      );
    }
    if (incrementUnread) await _conversationDao.incrementUnread(convId);
  }

  /// P2 最小实现：清空单个会话的本地消息，保留会话行。
  Future<int> clearConversation(String convId) =>
      _messageDao.clearConversation(convId);
}
