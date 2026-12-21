import 'dart:io';

import 'package:shelf/shelf.dart';

import '../http/api_exception.dart';
import '../http/api_response.dart';

/// 全局异常兜底：业务异常转统一错误信封，未知异常只记录日志并返回 INTERNAL。
Middleware errorMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      try {
        return await innerHandler(request);
      } on ApiException catch (error) {
        return jsonError(error.code, error.message, status: error.status);
      } catch (error, stackTrace) {
        stderr.writeln(
          '[ERROR] ${request.method} ${request.requestedUri.path} -> $error\n$stackTrace',
        );
        return jsonError('INTERNAL', '服务端内部错误，请稍后重试', status: 500);
      }
    };
  };
}
