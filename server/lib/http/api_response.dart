import 'dart:convert';

import 'package:shelf/shelf.dart';

/// 统一 JSON 响应头（UTF-8）。
const Map<String, String> kJsonHeaders = {
  'content-type': 'application/json; charset=utf-8',
};

/// REST 成功信封：`{ "data": ... }`。
Response jsonOk(Object? data, {int status = 200}) {
  return Response(
    status,
    body: jsonEncode({'data': data}),
    headers: kJsonHeaders,
  );
}

/// REST 失败信封：`{ "code": ..., "message": ... }`。
Response jsonError(String code, String message, {int status = 400}) {
  return Response(
    status,
    body: jsonEncode({'code': code, 'message': message}),
    headers: kJsonHeaders,
  );
}
