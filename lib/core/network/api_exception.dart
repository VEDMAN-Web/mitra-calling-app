import 'package:dio/dio.dart';

enum ApiErrorType {
  network,
  timeout,
  cancelled,
  badRequest,
  unauthorized,
  forbidden,
  notFound,
  conflict,
  server,
  unknown,
}

/// Every failed API call surfaces as one of these, with a message that is
/// safe to show the partner.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.type = ApiErrorType.unknown,
    this.statusCode,
  });

  final String message;
  final ApiErrorType type;
  final int? statusCode;

  /// True when the server rejected an uploaded photo or video (HTTP 422).
  bool get isContentRejected => statusCode == 422;

  static const String contentRejectedFallbackMessage =
      'This photo/video is not allowed. Please choose another one.';

  static const String _networkMessage =
      'No internet connection. Check your network and try again.';
  static const String _timeoutMessage =
      'The server is taking too long to respond. Please try again.';
  static const String _serverMessage =
      'Something went wrong on our side. Please try again shortly.';
  static const String _unknownMessage =
      'Something went wrong. Please try again.';
  static const String sessionExpiredMessage =
      'Your session has expired. Please log in again.';

  factory ApiException.fromDio(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiException(_timeoutMessage, type: ApiErrorType.timeout);
      case DioExceptionType.connectionError:
        return const ApiException(_networkMessage, type: ApiErrorType.network);
      case DioExceptionType.cancel:
        return const ApiException(
          'Request cancelled',
          type: ApiErrorType.cancelled,
        );
      case DioExceptionType.badCertificate:
        return const ApiException(_networkMessage, type: ApiErrorType.network);
      case DioExceptionType.badResponse:
        return ApiException.fromResponse(e.response);
      case DioExceptionType.unknown:
        if (e.error is ApiException) return e.error! as ApiException;
        return const ApiException(_networkMessage, type: ApiErrorType.network);
    }
  }

  factory ApiException.fromResponse(Response<dynamic>? response) {
    final code = response?.statusCode;
    final message = _messageFrom(response?.data);
    final type = switch (code) {
      400 || 422 => ApiErrorType.badRequest,
      401 => ApiErrorType.unauthorized,
      403 => ApiErrorType.forbidden,
      404 => ApiErrorType.notFound,
      409 => ApiErrorType.conflict,
      final int c when c >= 500 => ApiErrorType.server,
      _ => ApiErrorType.unknown,
    };
    final fallback = switch (code) {
      422 => contentRejectedFallbackMessage,
      _ => switch (type) {
        ApiErrorType.server => _serverMessage,
        ApiErrorType.unauthorized => sessionExpiredMessage,
        _ => _unknownMessage,
      },
    };
    return ApiException(
      type == ApiErrorType.server ? fallback : (message ?? fallback),
      type: type,
      statusCode: code,
    );
  }

  static String? _messageFrom(Object? data) {
    if (data is Map) {
      for (final key in const ['message', 'error', 'msg']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) return value;
        if (value is List && value.isNotEmpty) return value.join('\n');
      }
    }
    if (data is String && data.trim().isNotEmpty && data.length < 200) {
      return data;
    }
    return null;
  }

  /// Turns any error into a user-facing message.
  static String messageOf(Object error) =>
      error is ApiException ? error.message : _unknownMessage;

  @override
  String toString() => message;
}
