import 'dart:convert';

/// WS 关闭码（见 docs/protocol.md §1.4）。
class WsCloseCodes {
  static const int normal = 1000;
  static const int authFailed = 4001;
  static const int replaced = 4002;
  static const int heartbeatTimeout = 4003;
}

/// 解析后的客户端 WS 帧信封 `{t, id?, d?}`。
class WsFrame {
  const WsFrame({required this.t, this.id, this.d = const {}});

  final String t;
  final String? id;
  final Map<String, dynamic> d;

  /// 解析客户端文本帧；非法 JSON、缺少 `t` 或 `d` 非对象时返回 null。
  static WsFrame? tryParse(Object? raw) {
    if (raw is! String) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map) return null;
    final t = decoded['t'];
    if (t is! String || t.isEmpty) return null;
    final id = decoded['id'];
    final d = decoded['d'];
    if (d != null && d is! Map) return null;
    return WsFrame(
      t: t,
      id: id is String ? id : null,
      d: d is Map ? Map<String, dynamic>.from(d) : const {},
    );
  }
}

int nowMs() => DateTime.now().millisecondsSinceEpoch;

/// 构造服务端帧信封 `{t, id?, ts, d}`。
Map<String, dynamic> makeFrame(
  String t, {
  Map<String, dynamic>? d,
  String? id,
}) {
  return {
    't': t,
    if (id != null) 'id': id,
    'ts': nowMs(),
    'd': d ?? const <String, dynamic>{},
  };
}

String encodeFrame(String t, {Map<String, dynamic>? d, String? id}) =>
    jsonEncode(makeFrame(t, d: d, id: id));

String encodeErrorFrame(String code, String message, {String? refId}) =>
    encodeFrame('err', d: {
      'code': code,
      'message': message,
      if (refId != null) 'refId': refId,
    });
