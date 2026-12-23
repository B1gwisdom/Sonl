import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/data/local/dao/search_dao.dart';
import 'package:sonl/data/local/models/local_models.dart';
import 'package:sonl/features/search/search_controller.dart';

class _FakeSearchDao implements SearchDao {
  final List<String> queries = [];
  final Map<String, Completer<List<SearchHit>>> pending = {};

  @override
  Future<List<SearchHit>> search(
    String keyword, {
    int limitPerGroup = 50,
  }) {
    queries.add(keyword);
    final completer = Completer<List<SearchHit>>();
    pending[keyword] = completer;
    return completer.future;
  }

  @override
  Future<List<SearchHit>> searchMessages(
    String keyword, {
    required String convId,
    int limit = 100,
  }) {
    queries.add('$convId:$keyword');
    final completer = Completer<List<SearchHit>>();
    pending['$convId:$keyword'] = completer;
    return completer.future;
  }

  @override
  Future<void> upsertContacts(List<LocalContact> contacts) async {}
}

SearchHit _hit(String text) => SearchHit(
  kind: SearchHitKind.message,
  title: '会话',
  snippet: text,
  convId: 'conv_1',
  messageId: 'm_$text',
);

void main() {
  test('scheduleSearch 300ms 防抖，只执行最后一次查询', () async {
    final dao = _FakeSearchDao();
    final controller = SearchController(
      dao,
      debounce: const Duration(milliseconds: 60),
    );

    controller.scheduleSearch('图');
    controller.scheduleSearch('图书');
    controller.scheduleSearch('图书馆');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(dao.queries, isEmpty);

    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(dao.queries, ['图书馆']);
    expect(controller.state.loading, isTrue);
    expect(controller.state.query, '图书馆');

    dao.pending['图书馆']!.complete([_hit('图书馆')]);
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.loading, isFalse);
    expect(controller.state.hits.single.snippet, '图书馆');
    expect(controller.state.error, isNull);
    controller.dispose();
  });

  test('新查询清空旧结果，过期查询结果被丢弃', () async {
    final dao = _FakeSearchDao();
    final controller = SearchController(dao);

    final first = controller.search('旧');
    dao.pending['旧']!.complete([_hit('旧结果')]);
    await first;
    expect(controller.state.hits.single.snippet, '旧结果');

    final stale = controller.search('新');
    // 新查询发起后立即清空旧命中，避免展示不匹配结果。
    expect(controller.state.hits, isEmpty);
    expect(controller.state.loading, isTrue);

    final latest = controller.search('最新');
    dao.pending['最新']!.complete([_hit('最新结果')]);
    await latest;
    dao.pending['新']!.complete([_hit('新结果')]);
    await stale;

    expect(controller.state.query, '最新');
    expect(controller.state.hits.single.snippet, '最新结果');
    controller.dispose();
  });

  test('空关键字直接清空状态，清除防抖中的待执行查询', () async {
    final dao = _FakeSearchDao();
    final controller = SearchController(
      dao,
      debounce: const Duration(milliseconds: 50),
    );

    controller.scheduleSearch('图');
    controller.scheduleSearch('   ');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(dao.queries, isEmpty);
    expect(controller.state.query, '');
    expect(controller.state.hits, isEmpty);

    expect(controller.search('  '), completes);
    controller.dispose();
  });

  test('查询异常写入 error 且不保留 loading', () async {
    final dao = _FakeSearchDao();
    final controller = SearchController(dao);

    final future = controller.search('失败');
    dao.pending['失败']!.completeError(StateError('db closed'));
    await future;
    expect(controller.state.loading, isFalse);
    expect(controller.state.error, contains('搜索失败'));
    controller.dispose();
  });
}
