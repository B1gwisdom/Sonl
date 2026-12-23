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

/// 搜索控制器：300ms 防抖由页面负责，控制器只做查询与状态流转。
class SearchController extends StateNotifier<SearchState> {
  SearchController(this._dao) : super(const SearchState());

  final SearchDao _dao;
  int _generation = 0;

  Future<void> search(String keyword, {String? convId}) async {
    final trimmed = keyword.trim();
    final generation = ++_generation;
    if (trimmed.isEmpty) {
      state = const SearchState();
      return;
    }
    state = state.copyWith(loading: true, clearError: true, query: trimmed);
    try {
      final hits = convId == null
          ? await _dao.search(trimmed)
          : await _dao.searchMessages(trimmed, convId: convId);
      if (generation != _generation) return;
      state = state.copyWith(hits: hits, loading: false);
    } catch (e) {
      if (generation != _generation) return;
      state = state.copyWith(loading: false, error: '搜索失败：$e');
    }
  }

  void clear() {
    _generation++;
    state = const SearchState();
  }
}

final searchControllerProvider =
    StateNotifierProvider<SearchController, SearchState>((ref) {
      return SearchController(ref.read(searchDaoProvider));
    });
