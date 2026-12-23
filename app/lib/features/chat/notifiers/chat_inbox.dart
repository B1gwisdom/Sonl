import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/notifications/local_notifier.dart';
import 'message_notice.dart';
import 'unread_notifier.dart';

/// 应用级消息入口。每条收到的消息只从这里进入一次。
class ChatInbox extends ChangeNotifier {
  ChatInbox({
    required this.localNotifier,
    this.bannerDuration = const Duration(seconds: 4),
  }) {
    unread.addListener(_onUnreadChanged);
  }

  final LocalNotifier localNotifier;
  final Duration bannerDuration;
  final unread = UnreadNotifier();
  final _events = StreamController<MessageNotice>.broadcast(sync: true);
  Timer? _bannerTimer;
  MessageNotice? _banner;
  bool _foreground = true;
  String? _viewing;
  bool _disposed = false;

  Stream<MessageNotice> get events => _events.stream;
  MessageNotice? get banner => _banner;
  bool get isForeground => _foreground;

  void _onUnreadChanged() => notifyListeners();

  void setViewing(String? convId) {
    if (_disposed) return;
    _viewing = convId;
    unread.setViewing(_foreground ? convId : null);
    if (_banner?.convId == convId && convId != null) dismissBanner();
  }

  void setForeground(bool foreground) {
    if (_disposed) return;
    if (_foreground == foreground) return;
    _foreground = foreground;
    unread.setViewing(foreground ? _viewing : null);
    if (!foreground) dismissBanner();
    notifyListeners();
  }

  void receive(MessageNotice notice) {
    if (_disposed || !unread.record(notice)) return;
    _events.add(notice);
    if (unread.viewingConversation == notice.convId) return;
    if (_foreground) {
      _bannerTimer?.cancel();
      _banner = notice;
      _bannerTimer = Timer(bannerDuration, dismissBanner);
      notifyListeners();
    } else {
      unawaited(localNotifier.show(notice));
    }
  }

  void dismissBanner() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    if (_banner == null || _disposed) return;
    _banner = null;
    notifyListeners();
  }

  /// 退出登录时清空未读与横幅。
  void reset() {
    if (_disposed) return;
    dismissBanner();
    _viewing = null;
    unread.setViewing(null);
    unread.reset();
  }

  @override
  void dispose() {
    _disposed = true;
    _bannerTimer?.cancel();
    unread.removeListener(_onUnreadChanged);
    unread.dispose();
    unawaited(_events.close());
    super.dispose();
  }
}
