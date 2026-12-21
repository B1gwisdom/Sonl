/// 业务层主动抛出的可预期错误，由全局中间件转换为统一错误信封。
class ApiException implements Exception {
  ApiException(this.code, this.message, {this.status = 400});

  factory ApiException.validation(String message) =>
      ApiException('VALIDATION_ERROR', message, status: 400);

  factory ApiException.authInvalid([String message = '登录已过期，请重新登录']) =>
      ApiException('AUTH_INVALID', message, status: 401);

  factory ApiException.forbidden([String message = '无权访问该资源']) =>
      ApiException('FORBIDDEN', message, status: 403);

  factory ApiException.notFound([String message = '资源不存在']) =>
      ApiException('NOT_FOUND', message, status: 404);

  final String code;
  final String message;
  final int status;

  @override
  String toString() => 'ApiException($status $code: $message)';
}
