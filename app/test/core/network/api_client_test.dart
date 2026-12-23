import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/core/network/api_client.dart';
import 'package:sonl/core/network/error_mapper.dart';
import 'package:sonl/core/storage/token_store.dart';
import 'package:sonl/data/repositories/auth_repository.dart';
import 'package:sonl/data/repositories/user_repository.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

void main() {
  test('登录解包 data 信封并解析用户', () async {
    final adapter = _FakeAdapter(
      (_) async => _json({
        'data': {
          'token': 'jwt-token',
          'user': {
            'id': 'usr_1',
            'username': 'demo1',
            'nickname': '云朵一号',
            'avatar': 'avatar_01',
            'bio': null,
            'online': true,
            'lastSeenAt': 1766300000000,
            'createdAt': 1766200000000,
          },
        },
      }),
    );
    final dio = Dio()..httpClientAdapter = adapter;
    final store = InMemoryTokenStore();
    final client = ApiClient(
      tokenStore: store,
      baseUrl: 'http://localhost:8080',
      dio: dio,
    );
    final session = await ApiAuthRepository(client).login(
      username: 'demo1',
      password: '123456',
    );

    expect(session.token, 'jwt-token');
    expect(session.user.nickname, '云朵一号');
    expect(adapter.requests.single.path, '/auth/login');
    expect(adapter.requests.single.uri.toString(),
        'http://localhost:8080/api/auth/login');
  });

  test('已登录请求自动注入 Bearer Token', () async {
    final adapter = _FakeAdapter(
      (_) async => _json({
        'data': {
          'id': 'usr_1',
          'username': 'demo1',
          'nickname': '云朵一号',
          'createdAt': 1,
        },
      }),
    );
    final dio = Dio()..httpClientAdapter = adapter;
    final client = ApiClient(
      tokenStore: InMemoryTokenStore('abc123'),
      baseUrl: 'http://localhost:8080/',
      dio: dio,
    );
    final user = await ApiUserRepository(client).getMe();

    expect(user.id, 'usr_1');
    expect(adapter.requests.single.headers['Authorization'], 'Bearer abc123');
  });

  test('401 AUTH_INVALID 清理 Token 并触发失效回调', () async {
    final adapter = _FakeAdapter(
      (_) async => _json(
        {'code': 'AUTH_INVALID', 'message': '登录已失效'},
        status: 401,
      ),
    );
    final dio = Dio()..httpClientAdapter = adapter;
    final store = InMemoryTokenStore('old-token');
    var invalidated = 0;
    final client = ApiClient(
      tokenStore: store,
      baseUrl: 'http://localhost:8080',
      dio: dio,
    )..onAuthInvalid = () async => invalidated++;

    await expectLater(
      UserRepositoryApiCall.run(client),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', 'AUTH_INVALID')
            .having((e) => e.message, 'message', '登录已失效'),
      ),
    );
    expect(store.token, isNull);
    expect(invalidated, 1);
  });

  test('网络异常映射为可读中文提示', () async {
    final adapter = _FakeAdapter(
      (options) async => throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      ),
    );
    final dio = Dio()..httpClientAdapter = adapter;
    final client = ApiClient(
      tokenStore: InMemoryTokenStore(),
      baseUrl: 'http://localhost:8080',
      dio: dio,
    );
    await expectLater(
      UserRepositoryApiCall.run(client),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', 'NETWORK_ERROR')
            .having((e) => e.isNetworkError, 'isNetworkError', isTrue),
      ),
    );
  });
}

/// 便于在测试中触发一次需要鉴权的 GET /me。
abstract final class UserRepositoryApiCall {
  static Future<void> run(ApiClient client) async {
    await ApiUserRepository(client).getMe();
  }
}
