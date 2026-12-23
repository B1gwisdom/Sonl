import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sonl/data/local/app_database.dart';
import 'package:sonl/data/local/models/local_models.dart';
import 'package:sonl/data/repositories/local_message_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory tempDir;
  late String dbPath;
  late AppDatabase database;
  late LocalMessageRepository repository;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sonl_local_test_');
    dbPath = p.join(tempDir.path, 'sonl_test.db');
    database = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      databasePath: dbPath,
    );
    repository = LocalMessageRepository(database: database);
  });

  tearDown(() async {
    await database.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('乐观插入→ACK→补拉去重→按 seq 排序，重开数据库仍保留', () async {
    await repository.insertSending(
      const LocalMessage(
        clientMsgId: 'c2',
        convId: 'conv_1',
        senderId: 'usr_me',
        content: '第二条',
        createdAt: 2000,
      ),
    );
    await repository.markAcked(
      'c2',
      id: 'm2',
      seq: 2,
      createdAt: 2000,
    );
    await repository.insertSending(
      const LocalMessage(
        clientMsgId: 'c1',
        convId: 'conv_1',
        senderId: 'usr_me',
        content: '第一条',
        createdAt: 1000,
      ),
    );
    await repository.markAcked(
      'c1',
      id: 'm1',
      seq: 1,
      createdAt: 1000,
    );
    await repository.upsertFromServer(const [
      LocalMessage(
        clientMsgId: 'c1',
        id: 'm1',
        convId: 'conv_1',
        senderId: 'usr_me',
        seq: 1,
        content: '第一条',
        createdAt: 1000,
      ),
      LocalMessage(
        clientMsgId: 'c3',
        id: 'm3',
        convId: 'conv_1',
        senderId: 'usr_other',
        seq: 3,
        content: '第三条',
        createdAt: 3000,
      ),
    ]);
    // 重复补拉不会产生重复记录，也不会覆盖本地状态。
    final inserted = await repository.upsertFromServer(const [
      LocalMessage(
        clientMsgId: 'c3',
        id: 'm3',
        convId: 'conv_1',
        senderId: 'usr_other',
        seq: 3,
        content: '第三条',
        createdAt: 3000,
      ),
    ]);
    expect(inserted, 1);
    await repository.insertSending(
      const LocalMessage(
        clientMsgId: 'c4',
        convId: 'conv_1',
        senderId: 'usr_me',
        content: '待确认',
        createdAt: 4000,
      ),
    );

    final page = await repository.pageLocal('conv_1', limit: 30);
    expect(page.map((m) => m.clientMsgId), ['c1', 'c2', 'c3', 'c4']);
    expect(page.map((m) => m.seq), [1, 2, 3, 0]);
    expect(page.last.status, 'sending');

    await repository.markFailed('c4');
    expect((await repository.pageLocal('conv_1')).last.status, 'failed');

    await database.close();
    final reopened = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      databasePath: dbPath,
    );
    final repo2 = LocalMessageRepository(database: reopened);
    final restored = await repo2.pageLocal('conv_1', limit: 30);
    expect(restored.map((m) => m.clientMsgId), ['c1', 'c2', 'c3', 'c4']);
    expect(restored.last.isFailed, isTrue);
    await reopened.close();
  });

  test('收发消息更新会话预览与未读，按 seq 防重复累加', () async {
    await repository.upsertConversations(const [
      LocalConversation(
        id: 'conv_1',
        type: 'single',
        createdAt: 1,
        lastSeq: 0,
        lastMsgAt: 0,
        unread: 0,
      ),
    ]);

    await repository.recordIncoming(
      convId: 'conv_1',
      preview: '你好',
      createdAt: 3000,
      seq: 3,
    );
    var conversations = await repository.listConversations();
    expect(conversations.single.lastSeq, 3);
    expect(conversations.single.lastMsgPreview, '你好');
    expect(conversations.single.lastMsgAt, 3000);
    expect(conversations.single.unread, 1);

    // 同一 seq 的重复推送不再累加未读。
    await repository.recordIncoming(
      convId: 'conv_1',
      preview: '你好',
      createdAt: 3000,
      seq: 3,
    );
    conversations = await repository.listConversations();
    expect(conversations.single.unread, 1);

    await repository.recordIncoming(
      convId: 'conv_1',
      preview: '第二条',
      createdAt: 4000,
      seq: 4,
    );
    conversations = await repository.listConversations();
    expect(conversations.single.unread, 2);
    expect(conversations.single.lastMsgPreview, '第二条');

    await repository.recordOutgoing(
      convId: 'conv_1',
      preview: '我的回复',
      createdAt: 5000,
      seq: 5,
    );
    conversations = await repository.listConversations();
    expect(conversations.single.unread, 2);
    expect(conversations.single.lastMsgPreview, '我的回复');
    expect(conversations.single.lastSeq, 5);

    await repository.clearUnread('conv_1');
    expect(await repository.totalUnread(), 0);

    // 未缓存过的会话收到消息时自动建行。
    await repository.recordIncoming(
      convId: 'conv_new',
      preview: '新会话',
      createdAt: 6000,
      seq: 1,
    );
    final all = await repository.listConversations();
    expect(all.any((c) => c.id == 'conv_new' && c.unread == 1), isTrue);
  });

  test('clearConversation 清空会话本地消息但保留会话行', () async {
    await repository.insertSending(
      const LocalMessage(
        clientMsgId: 'c1',
        convId: 'conv_1',
        senderId: 'usr_me',
        content: 'hi',
        createdAt: 1000,
      ),
    );
    expect(await repository.clearConversation('conv_1'), 1);
    expect(await repository.pageLocal('conv_1'), isEmpty);
  });
}
