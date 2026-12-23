import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../data/local/app_database.dart';
import '../../data/local/dao/search_dao.dart';
import '../../data/local/models/local_models.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase.instance;
});

final searchDaoProvider = Provider<SearchDao>((ref) {
  return SearchDao(ref.read(appDatabaseProvider));
});

class SearchState {
  const SearchState({
    this.hits = const [],
    this.loading = false,
    this.error,
    this.query = '',
  });

  final List<SearchHit> hits;
  final bool loading;
  final String? error;
  final String query;

  SearchState copyWith({
    List<SearchHit>? hits,
    bool? loading,
    String? error,
    bool clearError = false,
    String? query,
  }) {
    return SearchState(
      hits: hits ?? this.hits,
      loading: loading ?? this.loading,
      error: clearError ? null : error ?? this.error,
      query: query ?? this.query,
    );
  }
}

/// 搜索控制器：内置 300ms 防抖，处理竞态（只采用最后一次查询结果）与空关键字清空。
class SearchController extends StateNotifier<SearchState> {
  SearchController(
    this._dao, {
    this.debounce = const Duration(milliseconds: 300),
  }) : super(const SearchState());

  final SearchDao _dao;
  final Duration debounce;
  Timer? _timer;
  int _generation = 0;

  /// 输入变化时调用：300ms 防抖后发起查询。
  void scheduleSearch(String keyword, {String? convId}) {
    _timer?.cancel();
    if (keyword.trim().isEmpty) {
      clear();
      return;
    }
    _timer = Timer(debounce, () {
      _timer = null;
      unawaited(search(keyword, convId: convId));
    });
  }

  /// 立即发起查询（忽略防抖）。
  Future<void> search(String keyword, {String? convId}) async {
    _timer?.cancel();
    _timer = null;
    final trimmed = keyword.trim();
    final generation = ++_generation;
    if (trimmed.isEmpty) {
      state = const SearchState();
      return;
    }
    // 新查询清空旧结果，避免展示与当前关键字不匹配的命中。
    state = SearchState(loading: true, query: trimmed);
    try {
      final hits = convId == null
          ? await _dao.search(trimmed)
          : await _dao.searchMessages(trimmed, convId: convId);
      if (generation != _generation) return;
      state = SearchState(hits: hits, loading: false, query: trimmed);
    } catch (e) {
      if (generation != _generation) return;
      state = SearchState(loading: false, query: trimmed, error: '搜索失败：$e');
    }
  }

  void clear() {
    _timer?.cancel();
    _timer = null;
    _generation++;
    state = const SearchState();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}

final searchControllerProvider =
    StateNotifierProvider<SearchController, SearchState>((ref) {
      return SearchController(ref.read(searchDaoProvider));
    });
