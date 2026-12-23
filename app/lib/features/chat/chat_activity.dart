import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/ws/presence_handler.dart';
import 'notifiers/read_receipt_notifier.dart';
import 'notifiers/typing_notifier.dart';

/// 应用可将协议事件交给此对象，并替换发送端实现。
abstract interface class ChatActivityTransport {
  Future<void> sendTyping(String convId, bool typing);
  Future<void> sendRead(String convId, int seq);
}

/// 本地演示只记录调用，不连接服务端。
class MockActivityTransport implements ChatActivityTransport {
  final typingCalls = <(String, bool)>[];
  final readCalls = <(String, int)>[];

  @override
  Future<void> sendTyping(String convId, bool typing) async {
    typingCalls.add((convId, typing));
  }

  @override
  Future<void> sendRead(String convId, int seq) async {
    readCalls.add((convId, seq));
  }
}

/// 由应用持有时可供多个会话共享，页面仅释放自己创建的实例。
class ChatActivity extends ChangeNotifier {
  ChatActivity({required this.transport}) {
    typing.addListener(notifyListeners);
    presence.addListener(notifyListeners);
    reads.addListener(notifyListeners);
  }

  final ChatActivityTransport transport;
  final typing = TypingNotifier();
  final presence = PresenceHandler();
  final reads = ReadReceiptNotifier();
  final _names = <(String, String), String>{};
  final _reporting = <String, int>{};

  String name(String convId, String userId) =>
      _names[(convId, userId)] ?? userId;

  void registerName(String convId, String userId, String name) {
    if (userId.isNotEmpty && name.isNotEmpty) _names[(convId, userId)] = name;
  }

  /// 由 WS 分发器传入帧类型和 d，未知或无效事件会被忽略。
  void handleFrame(String type, Map<String, dynamic> data) {
    if (type == 'presence') {
      presence.handle(data);
      return;
    }
    final conv = data['convId'];
    final user = data['userId'];
    if (conv is! String || user is! String || conv.isEmpty || user.isEmpty) {
      return;
    }
    if (type == 'typing' && data['typing'] is bool) {
      final nickname = data['nickname'];
      if (nickname is String) _names[(conv, user)] = nickname;
      typing.update(conv, user, data['typing'] as bool);
    } else if (type == 'msg.read' && data['seq'] is int) {
      reads.update(conv, user, data['seq'] as int);
    }
  }

  /// 上报失败时保留旧进度，下一次可重试。
  Future<void> reportRead(String convId, int seq) async {
    if (seq <= reads.reportedSeq(convId) || seq <= (_reporting[convId] ?? 0)) {
      return;
    }
    _reporting[convId] = seq;
    try {
      await transport.sendRead(convId, seq);
      reads.markReported(convId, seq);
    } finally {
      if (_reporting[convId] == seq) _reporting.remove(convId);
    }
  }

  @override
  void dispose() {
    typing.removeListener(notifyListeners);
    presence.removeListener(notifyListeners);
    reads.removeListener(notifyListeners);
    typing.dispose();
    presence.dispose();
    reads.dispose();
    super.dispose();
  }
}
