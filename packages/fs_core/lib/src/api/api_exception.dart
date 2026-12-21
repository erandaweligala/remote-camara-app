import 'package:dio/dio.dart';

/// A failed API call, mapped from the backend's RFC 9457 problem response.
class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.fieldErrors = const {},
  });

  /// Maps any Dio failure (HTTP error, timeout, offline) to an [ApiException].
  factory ApiException.fromDio(DioException e) {
    final response = e.response;
    if (response == null) {
      return const ApiException(
        statusCode: 0,
        code: 'NETWORK_ERROR',
        message: 'Cannot reach the server. Check your connection and try again.',
      );
    }
    final data = response.data;
    if (data is Map<String, dynamic>) {
      final fields = <String, String>{};
      final rawFields = data['fields'];
      if (rawFields is Map) {
        rawFields.forEach((k, v) => fields['$k'] = '$v');
      }
      return ApiException(
        statusCode: response.statusCode ?? 0,
        code: data['code'] as String? ?? 'HTTP_${response.statusCode}',
        message: data['detail'] as String? ?? 'Request failed',
        fieldErrors: fields,
      );
    }
    return ApiException(
      statusCode: response.statusCode ?? 0,
      code: 'HTTP_${response.statusCode}',
      message: 'Request failed (${response.statusCode})',
    );
  }

  final int statusCode;
  final String code;
  final String message;
  final Map<String, String> fieldErrors;

  bool get isNetworkError => statusCode == 0;
  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}
