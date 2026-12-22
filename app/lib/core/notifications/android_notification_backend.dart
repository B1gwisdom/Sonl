import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../features/chat/notifiers/message_notice.dart';
import 'local_notifier.dart';

/// Android 平台的本地通知适配器。
class AndroidNotificationBackend implements LocalNotificationBackend {
  final _plugin = FlutterLocalNotificationsPlugin();
  int _nextId = 0;

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> initialize(void Function(String) onTap) async {
    if (!_supported) return false;
    await _plugin.initialize(
      settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (response) {
        final id = response.payload;
        if (id != null && id.isNotEmpty) onTap(id);
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final id = launch?.notificationResponse?.payload;
    if (launch?.didNotificationLaunchApp == true &&
        id != null &&
        id.isNotEmpty) {
      onTap(id);
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.areNotificationsEnabled() ??
        false;
  }

  @override
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    return await android.requestNotificationsPermission() ??
        await android.areNotificationsEnabled() ??
        false;
  }

  @override
  Future<void> show(MessageNotice notice) async {
    if (!_supported) return;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'sonl_messages',
        '聊天消息',
        channelDescription: '聊天消息提醒',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    await _plugin.show(
      id: _nextId++,
      title: notice.title,
      body: notice.isGroup
          ? '${notice.senderName}：${notice.preview}'
          : notice.preview,
      notificationDetails: details,
      payload: notice.convId,
    );
  }
}
