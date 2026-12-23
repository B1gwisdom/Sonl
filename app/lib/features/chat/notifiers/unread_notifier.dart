import 'package:flutter/foundation.dart';

import 'message_notice.dart';

/// 按会话记录未读，去重记录在清零后仍保留。
class UnreadNotifier extends ChangeNotifier {
  final _counts = <String, int>{};
  final _seen = <(String, String)>{};
  String? _viewing;

  String? get viewingConversation => _viewing;
  int count(String convId) => _counts[convId] ?? 0;
  int get total => _counts.values.fold(0, (sum, value) => sum + value);

  /// 返回是否为首次收到的他人消息。
  bool record(MessageNotice notice) {
    if (!_seen.add((notice.convId, notice.messageKey))) return false;
    if (notice.message.isMine) return false;
    if (_viewing != notice.convId) {
      _counts.update(notice.convId, (n) => n + 1, ifAbsent: () => 1);
      notifyListeners();
    }
    return true;
  }

  void setViewing(String? convId) {
    final changed = _viewing != convId;
    _viewing = convId;
    final cleared = convId != null && _counts.remove(convId) != null;
    if (changed || cleared) notifyListeners();
  }

  void clear(String convId) {
    if (_counts.remove(convId) != null) notifyListeners();
  }

  /// 将会话列表的未读计数并入本地统计，只增不减（进入会话后由 [setViewing] 清零）。
  void syncCounts(Map<String, int> counts) {
    var changed = false;
    counts.forEach((convId, count) {
      if (count <= 0) return;
      final current = _counts[convId] ?? 0;
      if (count > current) {
        _counts[convId] = count;
        changed = true;
      }
    });
    if (changed) notifyListeners();
  }

  void reset() {
    if (_counts.isEmpty) return;
    _counts.clear();
    notifyListeners();
  }
}
