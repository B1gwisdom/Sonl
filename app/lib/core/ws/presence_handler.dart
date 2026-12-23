import 'package:flutter/foundation.dart';

enum PresenceStatus { online, offline, unknown }

/// 列表和聊天页可以共同监听此实例。
class PresenceHandler extends ChangeNotifier {
  final _statuses = <String, PresenceStatus>{};
  final _lastSeen = <String, DateTime>{};

  PresenceStatus status(String userId) =>
      _statuses[userId] ?? PresenceStatus.unknown;
  DateTime? lastSeen(String userId) => _lastSeen[userId];

  void update(String userId, bool online, {DateTime? lastSeenAt}) {
    if (userId.isEmpty) return;
    final next = online ? PresenceStatus.online : PresenceStatus.offline;
    if (status(userId) == next && _lastSeen[userId] == lastSeenAt) return;
    _statuses[userId] = next;
    if (lastSeenAt == null) {
      _lastSeen.remove(userId);
    } else {
      _lastSeen[userId] = lastSeenAt;
    }
    notifyListeners();
  }

  /// 接受协议的 d 对象，忽略格式不正确的事件。
  void handle(Map<String, dynamic> data) {
    final id = data['userId'];
    final online = data['online'];
    final seen = data['lastSeenAt'];
    if (id is! String || online is! bool) return;
    DateTime? time;
    if (seen is int && seen >= 0 && seen <= 8640000000000000) {
      time = DateTime.fromMillisecondsSinceEpoch(seen);
    }
    update(id, online, lastSeenAt: time);
  }
}
