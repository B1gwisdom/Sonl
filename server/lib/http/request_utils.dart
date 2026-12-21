import 'dart:convert';

import 'package:shelf/shelf.dart';

import 'api_exception.dart';

/// 读取并解析 JSON 对象请求体；不合法时抛出 VALIDATION_ERROR。
Future<Map<String, dynamic>> readJsonMap(Request request) async {
  final raw = await request.readAsString();
  if (raw.trim().isEmpty) {
    throw ApiException.validation('请求体不能为空');
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    throw ApiException.validation('请求体不是合法的 JSON');
  }
  if (decoded is Map<String, dynamic>) return decoded;
  if (decoded is Map) return Map<String, dynamic>.from(decoded);
  throw ApiException.validation('请求体必须是 JSON 对象');
}
