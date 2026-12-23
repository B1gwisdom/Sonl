import 'package:dio/dio.dart';

/// 统一的可读错误模型：REST 错误码 + 中文提示 + HTTP 状态码。
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
  });

  final String code;
  final String message;
  final int? statusCode;

  bool get isAuthInvalid => code == 'AUTH_INVALID';
  bool get isBadCredential => code == 'AUTH_BAD_CREDENTIAL';
  bool get isUserExists => code == 'USER_EXISTS';
  bool get isNetworkError =>
      code == 'NETWORK_ERROR' ||
      code == 'NETWORK_TIMEOUT' ||
      code == 'NETWORK_CANCELLED';

  @override
  String toString() => message;
}

/// 把 Dio 异常映射为可读的中文提示（协议 §1.4）。
ApiException mapDioException(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return ApiException(
        code: 'NETWORK_TIMEOUT',
        message: '请求超时，请检查网络后重试',
        statusCode: error.response?.statusCode,
      );
    case DioExceptionType.connectionError:
      return ApiException(
        code: 'NETWORK_ERROR',
        message: '无法连接服务器，请检查网络或服务地址',
        statusCode: error.response?.statusCode,
      );
    case DioExceptionType.cancel:
      return const ApiException(
        code: 'NETWORK_CANCELLED',
        message: '请求已取消',
      );
    case DioExceptionType.badCertificate:
      return const ApiException(
        code: 'NETWORK_ERROR',
        message: '安全证书校验失败',
      );
    case DioExceptionType.badResponse:
    case DioExceptionType.unknown:
      break;
  }

  final response = error.response;
  final status = response?.statusCode;
  final data = response?.data;
  if (data is Map) {
    final map = data.cast<String, dynamic>();
    final code = map['code'] as String?;
    final message = map['message'] as String?;
    if (code != null && code.isNotEmpty) {
      return ApiException(
        code: code,
        message: (message == null || message.isEmpty)
            ? _fallbackMessage(code, status)
            : message,
        statusCode: status,
      );
    }
    if (message != null && message.isNotEmpty) {
      return ApiException(
        code: _codeForStatus(status),
        message: message,
        statusCode: status,
      );
    }
  }
  if (response == null) {
    return const ApiException(
      code: 'NETWORK_ERROR',
      message: '网络连接失败，请稍后重试',
    );
  }
  return ApiException(
    code: _codeForStatus(status),
    message: _fallbackMessage(_codeForStatus(status), status),
    statusCode: status,
  );
}

String _codeForStatus(int? status) {
  return switch (status) {
    400 => 'VALIDATION_ERROR',
    401 => 'AUTH_INVALID',
    403 => 'FORBIDDEN',
    404 => 'NOT_FOUND',
    409 => 'USER_EXISTS',
    500 => 'INTERNAL',
    _ => 'HTTP_ERROR',
  };
}

String _fallbackMessage(String code, int? status) {
  return switch (code) {
    'AUTH_INVALID' => '登录已失效，请重新登录',
    'AUTH_BAD_CREDENTIAL' => '账号或口令错误',
    'USER_EXISTS' => '用户名已被占用',
    'FORBIDDEN' => '没有权限执行该操作',
    'NOT_FOUND' => '资源不存在',
    'VALIDATION_ERROR' => '参数不合法',
    'INTERNAL' => '服务器内部错误，请稍后重试',
    _ => status == null ? '请求失败，请稍后重试' : '请求失败（$status）',
  };
}
