import 'package:dio/dio.dart';
import 'package:fs_core/fs_core.dart';

import 'token_store.dart';

/// Adds the access token to requests and, on a 401, rotates the refresh token once and retries.
///
/// It is a [QueuedInterceptor], so concurrent 401s are handled one at a time: requests that failed
/// with a token that has since been rotated are simply retried with the new one.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({required this.tokens, required this.dio, required this.refreshDio, required this.onSessionExpired});

  final TokenStore tokens;

  /// The client this interceptor is attached to (used for retries).
  final Dio dio;

  /// A separate client without this interceptor, used only for `/auth/refresh`.
  final Dio refreshDio;
  final void Function() onSessionExpired;

  static const _retriedKey = 'fs.retried';
  static const _publicPaths = {'/auth/login', '/auth/register', '/auth/refresh', '/auth/logout', '/auth/mfa/verify'};

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (!_publicPaths.contains(options.path)) {
      final access = await tokens.accessToken();
      if (access != null) options.headers['Authorization'] = 'Bearer $access';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final request = err.requestOptions;
    if (err.response?.statusCode != 401 || _publicPaths.contains(request.path) || request.extra[_retriedKey] == true) {
      return handler.next(err);
    }

    final sentWith = request.headers['Authorization'];
    final current = await tokens.accessToken();
    if (current == null) return handler.next(err);

    // Only refresh if nobody else has done so since this request was sent.
    if (sentWith == 'Bearer $current') {
      final refreshed = await _refresh();
      if (!refreshed) {
        onSessionExpired();
        return handler.next(err);
      }
    }

    try {
      request.extra[_retriedKey] = true;
      request.headers['Authorization'] = 'Bearer ${await tokens.accessToken()}';
      handler.resolve(await dio.fetch<dynamic>(request));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Future<bool> _refresh() async {
    final refresh = await tokens.refreshToken();
    if (refresh == null) return false;
    try {
      final res = await refreshDio.post<Map<String, dynamic>>('/auth/refresh', data: {'refreshToken': refresh});
      await tokens.save(TokenPair.fromJson(res.data!));
      return true;
    } on DioException {
      await tokens.clear();
      return false;
    }
  }
}
