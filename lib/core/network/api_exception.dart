enum ApiErrorType {
  timeout,
  noConnection,
  unauthorized,
  server,
  client,
  cancelled,
  parsing,
  unknown,
}

/// Single error type thrown by the network layer; [message] is user-presentable.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.type = ApiErrorType.unknown,
    this.statusCode,
  });

  final String message;
  final ApiErrorType type;
  final int? statusCode;

  @override
  String toString() => 'ApiException($type, $statusCode): $message';
}
