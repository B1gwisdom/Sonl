import 'package:flutter/foundation.dart';

/// 每个成员的已读位置和本人的上报位置分别保存。
class ReadReceiptNotifier extends ChangeNotifier {
  final _peer = <(String, String), int>{};
  final _reported = <String, int>{};

  int readSeq(String convId, String userId) => _peer[(convId, userId)] ?? 0;
  int reportedSeq(String convId) => _reported[convId] ?? 0;

  bool update(String convId, String userId, int seq) {
    if (convId.isEmpty || userId.isEmpty || seq <= readSeq(convId, userId)) {
      return false;
    }
    _peer[(convId, userId)] = seq;
    notifyListeners();
    return true;
  }

  bool markReported(String convId, int seq) {
    if (convId.isEmpty || seq <= reportedSeq(convId)) return false;
    _reported[convId] = seq;
    return true;
  }
}
