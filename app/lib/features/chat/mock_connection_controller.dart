import 'dart:async';

import 'package:flutter/foundation.dart';

/// 仅用于本地演示的连接状态。
enum MockConnectionStatus { disconnected, connecting, connected }

/// 模拟断线和恢复，页面退出时取消尚未执行的定时器。
class MockConnectionController extends ChangeNotifier {
  MockConnectionController({
    this.offlineDuration = const Duration(seconds: 2),
    this.connectingDuration = const Duration(seconds: 1),
  });

  final Duration offlineDuration;
  final Duration connectingDuration;
  MockConnectionStatus _status = MockConnectionStatus.connected;
  Timer? _timer;
  bool _disposed = false;

  MockConnectionStatus get status => _status;
  bool get isConnected => _status == MockConnectionStatus.connected;

  void simulateDisconnect() {
    if (_disposed) return;
    _timer?.cancel();
    _setStatus(MockConnectionStatus.disconnected);
    _timer = Timer(offlineDuration, () {
      _setStatus(MockConnectionStatus.connecting);
      _timer = Timer(connectingDuration, restore);
    });
  }

  void restore() {
    if (_disposed) return;
    _timer?.cancel();
    _timer = null;
    _setStatus(MockConnectionStatus.connected);
  }

  void _setStatus(MockConnectionStatus value) {
    if (_disposed || _status == value) return;
    _status = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
