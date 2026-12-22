import '../../features/chat/notifiers/message_notice.dart';

/// 平台实现负责权限和展示，点击时返回会话 ID。
abstract interface class LocalNotificationBackend {
  Future<bool> initialize(void Function(String convId) onTap);
  Future<bool> requestPermission();
  Future<void> show(MessageNotice notice);
}

class UnavailableNotificationBackend implements LocalNotificationBackend {
  const UnavailableNotificationBackend();

  @override
  Future<bool> initialize(void Function(String) onTap) async => false;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> show(MessageNotice notice) async {}
}

/// 通知不可用或被拒绝时，消息和未读计数继续正常工作。
class LocalNotifier {
  LocalNotifier(this.backend);
  final LocalNotificationBackend backend;
  bool _allowed = false;
  bool get allowed => _allowed;

  Future<void> initialize(void Function(String) onTap) async {
    try {
      _allowed = await backend.initialize(onTap);
    } catch (_) {
      _allowed = false;
    }
  }

  /// 由用户在前台主动选择开启通知时调用。
  Future<bool> requestPermission() async {
    try {
      return _allowed = await backend.requestPermission();
    } catch (_) {
      return _allowed = false;
    }
  }

  Future<bool> show(MessageNotice notice) async {
    if (!_allowed) return false;
    try {
      await backend.show(notice);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// 浏览器演示和测试使用，不会产生系统通知。
class MockLocalNotificationBackend implements LocalNotificationBackend {
  MockLocalNotificationBackend({this.grantPermission = true});
  final bool grantPermission;
  MessageNotice? lastNotification;
  void Function(String)? _onTap;

  @override
  Future<bool> initialize(void Function(String) onTap) async {
    _onTap = onTap;
    return false;
  }

  @override
  Future<bool> requestPermission() async => grantPermission;

  @override
  Future<void> show(MessageNotice notice) async => lastNotification = notice;

  void tapLast() {
    final notice = lastNotification;
    if (notice != null) _onTap?.call(notice.convId);
  }
}
