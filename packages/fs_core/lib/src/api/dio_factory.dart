import 'package:dio/dio.dart';

import 'api_config.dart';
import 'api_exception.dart';

/// Builds a Dio client for the API root with sane timeouts and JSON defaults.
Dio createDio(ApiConfig config) {
  return Dio(
    BaseOptions(
      baseUrl: config.apiRoot,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
    ),
  );
}

/// Runs [call] and converts Dio failures into [ApiException].
Future<T> guardApi<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
}
