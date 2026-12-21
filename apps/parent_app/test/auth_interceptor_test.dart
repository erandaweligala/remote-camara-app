import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';
import 'package:parent_app/core/auth_interceptor.dart';
import 'package:parent_app/core/token_store.dart';

/// Scripted HTTP adapter: responds per path, records requests.
class ScriptedAdapter implements HttpClientAdapter {
  ScriptedAdapter(this.handler);

  final ResponseBody Function(RequestOptions) handler;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

Map<String, dynamic> tokens(String a, String r) => {
  'accessToken': a,
  'accessTokenExpiresAt': '2030-01-01T00:00:00Z',
  'refreshToken': r,
  'refreshTokenExpiresAt': '2030-01-01T00:00:00Z',
};

void main() {
  late TokenStore store;
  late Dio dio;
  late Dio refreshDio;
  var expired = 0;

  void wire(ScriptedAdapter api, ScriptedAdapter refresh) {
    dio = Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = api;
    refreshDio = Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = refresh;
    dio.interceptors.add(
      AuthInterceptor(tokens: store, dio: dio, refreshDio: refreshDio, onSessionExpired: () => expired++),
    );
  }

  setUp(() async {
    expired = 0;
    store = TokenStore(InMemoryKeyValueStore());
    await store.save(TokenPair.fromJson(tokens('old-access', 'old-refresh')));
  });

  test('refreshes once on 401 and retries with the new token', () async {
    final api = ScriptedAdapter(
      (o) => o.headers['Authorization'] == 'Bearer new-access'
          ? jsonBody(200, {'ok': true})
          : jsonBody(401, {'code': 'UNAUTHORIZED'}),
    );
    final refresh = ScriptedAdapter((o) => jsonBody(200, tokens('new-access', 'new-refresh')));
    wire(api, refresh);

    final res = await dio.get<Map<String, dynamic>>('/me');
    expect(res.data, {'ok': true});
    expect(refresh.requests, hasLength(1));
    expect(jsonDecode(jsonEncode(refresh.requests.single.data)), {'refreshToken': 'old-refresh'});
    expect(await store.refreshToken(), 'new-refresh');
    expect(expired, 0);
  });

  test('clears the session and reports expiry when refresh is rejected', () async {
    final api = ScriptedAdapter((o) => jsonBody(401, {'code': 'UNAUTHORIZED'}));
    final refresh = ScriptedAdapter((o) => jsonBody(401, {'code': 'INVALID_REFRESH_TOKEN'}));
    wire(api, refresh);

    await expectLater(dio.get<void>('/me'), throwsA(isA<DioException>()));
    expect(expired, 1);
    expect(await store.hasSession(), isFalse);
  });

  test('does not attach tokens to or refresh for auth endpoints', () async {
    final api = ScriptedAdapter((o) => jsonBody(401, {'code': 'INVALID_CREDENTIALS'}));
    final refresh = ScriptedAdapter((o) => throw StateError('must not refresh'));
    wire(api, refresh);

    await expectLater(dio.post<void>('/auth/login', data: {}), throwsA(isA<DioException>()));
    await expectLater(dio.post<void>('/auth/mfa/verify', data: {}), throwsA(isA<DioException>()));
    expect(api.requests.map((r) => r.headers.containsKey('Authorization')), everyElement(isFalse));
    expect(refresh.requests, isEmpty);
  });
}
