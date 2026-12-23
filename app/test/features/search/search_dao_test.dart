import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sonl/data/local/app_database.dart';
import 'package:sonl/data/local/dao/search_dao.dart';
import 'package:sonl/data/local/models/local_models.dart';
import 'package:sonl/data/repositories/local_message_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory tempDir;
  late AppDatabase database;
  late LocalMessageRepository repository;
  late SearchDao dao;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sonl_search_test_');
    database = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      databasePath: p.join(tempDir.path, 'search_test.db'),
    );
    repository = LocalMessageRepository(database: database);
    dao = SearchDao(database);

    await repository.upsertConversations(const [
      LocalConversation(
        id: 'conv_1',
        type: 'single',
        name: '小明',
        createdAt: 1,
        lastMsgAt: 4000,
        lastSeq: 2,
      ),
      LocalConversation(
        id: 'conv_group',
        type: 'group',
        name: '学习群',
        createdAt: 1,
        lastMsgAt: 5000,
        lastSeq: 3,
      ),
    ]);
    await repository.upsertFromServer(const [
      LocalMessage(
        clientMsgId: 'c1',
        id: 'm1',
        convId: 'conv_1',
        senderId: 'usr_me',
        seq: 1,
        content: '今天去图书馆吗',
        createdAt: 1000,
      ),
      LocalMessage(
        clientMsgId: 'c2',
        id: 'm2',
        convId: 'conv_1',
        senderId: 'usr_other',
        seq: 2,
        content: '好呀，图书馆见',
        createdAt: 2000,
      ),
      LocalMessage(
        clientMsgId: 'c3',
        id: 'm3',
        convId: 'conv_group',
        senderId: 'usr_other',
        seq: 3,
        content: '学习群图书馆集合',
        createdAt: 3000,
      ),
      LocalMessage(
        clientMsgId: 'c4',
        id: 'm4',
        convId: 'conv_group',
        senderId: 'usr_other',
        seq: 4,
        content: '进度 100% 完成',
        createdAt: 4000,
      ),
      LocalMessage(
        clientMsgId: 'c5',
        id: 'm5',
        convId: 'conv_group',
        senderId: 'usr_other',
        seq: 5,
        content: 'hello_world',
        createdAt: 5000,
      ),
    ]);
    await repository.cacheContacts(const [
      LocalContact(
        id: 'usr_other',
        username: 'demo2',
        nickname: '小明',
        isFriend: true,
      ),
      LocalContact(id: 'usr_3', username: 'demo3', nickname: '小红'),
    ]);
  });

  tearDown(() async {
    await database.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('全局搜索按消息/联系人/群聊分组返回，消息按时间倒序', () async {
    final hits = await dao.search('图书馆');
    final messages = hits
        .where((hit) => hit.kind == SearchHitKind.message)
        .toList();
    expect(messages, hasLength(3));
    expect(messages.map((hit) => hit.snippet), [
      '学习群图书馆集合',
      '好呀，图书馆见',
      '今天去图书馆吗',
    ]);
    expect(messages.first.convId, 'conv_group');
    expect(messages.last.title, '小明');
    expect(messages.last.messageId, 'm1');
    expect(messages.last.refId, 'c1');

    final contacts = await dao.search('小明');
    expect(
      contacts
          .where((hit) => hit.kind == SearchHitKind.contact)
          .map((hit) => hit.refId),
      contains('usr_other'),
    );

    final groups = await dao.search('学习');
    expect(
      groups
          .where((hit) => hit.kind == SearchHitKind.group)
          .map((hit) => hit.title),
      ['学习群'],
    );
  });

  test('关键字中的 % 与 _ 被转义，不会当作通配符', () async {
    final percent = await dao.search('%');
    expect(percent.map((hit) => hit.snippet), ['进度 100% 完成']);

    final underscore = await dao.search('_');
    expect(underscore.map((hit) => hit.snippet), ['hello_world']);

    expect(await dao.search('   '), isEmpty);
  });

  test('会话内搜索只返回指定会话的消息，并保留定位 id', () async {
    final hits = await dao.searchMessages('图书馆', convId: 'conv_1');
    expect(hits, hasLength(2));
    expect(hits.every((hit) => hit.convId == 'conv_1'), isTrue);
    expect(hits.first.snippet, '好呀，图书馆见');
    expect(hits.first.messageId, 'm2');
    expect(hits.first.refId, 'c2');
  });
}
