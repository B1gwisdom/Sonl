import 'dart:async';

import 'package:flutter/foundation.dart';

/// 输入状态按会话和成员隔离，超时后自动清除。
class TypingNotifier extends ChangeNotifier {
  TypingNotifier({this.timeout = const Duration(seconds: 3)});

  final Duration timeout;
  final _timers = <(String, String), Timer>{};

  List<String> users(String convId) => [
    for (final key in _timers.keys)
      if (key.$1 == convId) key.$2,
  ];

  void update(String convId, String userId, bool typing) {
    if (convId.isEmpty || userId.isEmpty) return;
    final key = (convId, userId);
    final existed = _timers.containsKey(key);
    _timers.remove(key)?.cancel();
    if (typing) {
      _timers[key] = Timer(timeout, () {
        _timers.remove(key);
        notifyListeners();
      });
    }
    if (existed != typing) notifyListeners();
  }

  void clearConversation(String convId) {
    final keys = _timers.keys.where((key) => key.$1 == convId).toList();
    for (final key in keys) {
      _timers.remove(key)?.cancel();
    }
    if (keys.isNotEmpty) notifyListeners();
  }

  @override
  void dispose() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    super.dispose();
  }
}
