import 'dart:convert';

/// 协议 WS 帧信封：`{ t, id?, ts?, d }`。
class WsFrame {
  const WsFrame({
    required this.type,
    this.id,
    this.ts,
    this.data = const <String, dynamic>{},
  });

  factory WsFrame.fromJson(Map<String, dynamic> json) {
    final type = json['t'];
    if (type is! String || type.isEmpty) {
      throw const FormatException('WS 帧缺少 t 字段');
    }
    final rawId = json['id'];
    final rawTs = json['ts'];
    final rawData = json['d'];
    return WsFrame(
      type: type,
      id: rawId is String ? rawId : null,
      ts: rawTs is int ? rawTs : null,
      data: rawData is Map<Object?, Object?>
          ? Map<String, dynamic>.from(rawData)
          : const <String, dynamic>{},
    );
  }

  /// 帧类型（`t`）。
  final String type;
  final String? id;
  final int? ts;
  final Map<String, dynamic> data;

  /// 解析文本或已解码 Map；格式非法返回 null，不抛出异常。
  static WsFrame? tryParse(Object? raw) {
    try {
      final Object? decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! Map<Object?, Object?>) return null;
      return WsFrame.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      't': type,
      if (id != null) 'id': id,
      if (ts != null) 'ts': ts,
      'd': data,
    };
  }

  String encode() => jsonEncode(toJson());

  @override
  String toString() => 'WsFrame($type, id: $id, data: $data)';
}
