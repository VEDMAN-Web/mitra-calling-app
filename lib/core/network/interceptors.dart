import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../constants/app_strings.dart';
import 'api_endpoints.dart';
import 'api_exception.dart';
import 'token_manager.dart';

/// Adds `Authorization: Bearer <token>` when a token is stored.
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._tokenManager);

  final TokenManager _tokenManager;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _tokenManager.token;
    if (token != null && !options.headers.containsKey('Authorization')) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }
}

/// Logs requests/responses in debug builds only. Secrets are masked.
///
/// The Video, Discover and Call Log APIs get a detailed, labelled log
/// (`[VIDEO API]`, `[DISCOVER API]`, `[CALL LOG API]`): method and URL,
/// headers (Authorization and cookies masked), query parameters, request body, status,
/// duration, the complete response as indented JSON, and the error details
/// when a request fails. Every other API keeps the short `[API]` log.
/// Logging only reads the request and response; nothing sent is changed.
class DebugLogInterceptor extends Interceptor {
  static const Set<String> _secretKeys = {
    'token',
    'rtctoken',
    'agoratoken',
    'accesstoken',
    'refreshtoken',
    'authorization',
    'cookie',
    'set-cookie',
    'password',
  };

  /// Where the request start time is kept (for the duration).
  static const String _startKey = 'debug_log_start';

  /// Redacts secret values from maps/lists before logging.
  static Object? _redact(Object? value) {
    if (value is Map) {
      return {
        for (final e in value.entries)
          e.key: _secretKeys.contains('${e.key}'.toLowerCase())
              ? '***'
              : _redact(e.value),
      };
    }
    if (value is List) return value.map(_redact).toList();
    return value;
  }

  static String _mask(Object? body) => _redact(body).toString();

  /// The token-only API's body holds an Agora token: redact secret keys via
  /// [_mask] while keeping non-secret fields like `videoUrl` & `isDirectVideo`.
  static String _body(RequestOptions options, Object? data) {
    if (options.uri.path.endsWith(ApiEndpoints.callToken)) {
      return _mask(data);
    }
    return _mask(data);
  }

  /// Indented JSON (falls back to plain text), secrets masked.
  static String _pretty(Object? value) {
    if (value == null) return '(none)';
    if (value is FormData) {
      return 'FormData fields: ${_redact(Map.fromEntries(value.fields))}, '
          'files: ${value.files.map((f) => '${f.key}: ${f.value.filename}').toList()}';
    }
    try {
      return const JsonEncoder.withIndent('  ').convert(_redact(value));
    } catch (_) {
      return '${_redact(value)}';
    }
  }

  /// The detailed label for this request, or null for the short log.
  static String? _labelFor(RequestOptions options) {
    final path = options.uri.path;
    if (path.endsWith('/call-log')) return 'CALL LOG API';
    if (RegExp(r'/api/discover/[^/]+/videos(/fallback)?$').hasMatch(path)) {
      return 'VIDEO API';
    }
    if (path.endsWith(ApiEndpoints.discover)) return 'DISCOVER API';
    return null;
  }

  void _log(String message) {
    if (kDebugMode) debugPrint('[API] $message');
  }

  /// Prints every line under [label]. Long lines are split, so the Android
  /// log (about 1000 characters per line) never cuts a response short.
  void _detailed(String label, String message) {
    if (!kDebugMode) return;
    const chunk = 800;
    for (final line in message.split('\n')) {
      for (var i = 0; i < line.length || i == 0; i += chunk) {
        final end = i + chunk < line.length ? i + chunk : line.length;
        debugPrint('[$label] ${line.substring(i, end)}');
      }
    }
  }

  static String _duration(RequestOptions options) {
    final start = options.extra[_startKey];
    if (start is! DateTime) return '';
    return ' (${DateTime.now().difference(start).inMilliseconds} ms)';
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final label = _labelFor(options);
    if (label == null) {
      _log('--> ${options.method} ${options.uri}');
    } else {
      options.extra[_startKey] = DateTime.now();
      _detailed(
        label,
        '==================== REQUEST ====================\n'
        '--> ${options.method} ${options.uri}\n'
        'Headers: ${_pretty(options.headers)}\n'
        'Query parameters: '
        '${options.queryParameters.isEmpty ? '(none)' : _pretty(options.queryParameters)}\n'
        'Body: ${_pretty(options.data)}',
      );
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final options = response.requestOptions;
    final label = _labelFor(options);
    if (label == null) {
      _log(
        '<-- ${response.statusCode} ${options.uri}\n'
        '${_body(options, response.data)}',
      );
    } else {
      _detailed(
        label,
        '==================== RESPONSE ===================\n'
        '<-- ${response.statusCode} ${response.statusMessage ?? ''} '
        '${options.method} ${options.uri}${_duration(options)}\n'
        'Data: ${_pretty(response.data)}',
      );
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final options = err.requestOptions;
    final label = _labelFor(options);
    if (label == null) {
      _log(
        '<-- ERROR ${err.response?.statusCode} ${options.uri} '
        '(${err.type.name}) ${_body(options, err.response?.data)}',
      );
    } else {
      final cause = err.error;
      _detailed(
        label,
        '===================== ERROR =====================\n'
        '<-- ERROR ${err.response?.statusCode ?? '(no response)'} '
        '${options.method} ${options.uri}${_duration(options)}\n'
        'Type: ${err.type.name}\n'
        'Message: ${err.message ?? '(none)'}\n'
        'Exception: ${cause is ApiException ? '${cause.type.name}: ${cause.message}' : cause ?? '(none)'}\n'
        'Error response: ${_pretty(err.response?.data)}',
      );
    }
    handler.next(err);
  }
}

/// Clears the stored token on 401 and notifies [onUnauthorized].
class UnauthorizedInterceptor extends Interceptor {
  UnauthorizedInterceptor(this._tokenManager, {this.onUnauthorized});

  final TokenManager _tokenManager;
  final VoidCallback? onUnauthorized;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode == 401) {
      debugPrint(
        '[AUTH_DEBUG] 401 Unauthorized on ${err.requestOptions.method} '
        '${err.requestOptions.uri} -> clearing token\n${StackTrace.current}',
      );
      await _tokenManager.clearToken();
      onUnauthorized?.call();
    }
    handler.next(err);
  }
}

/// Asks again when the server is restarting (it answers 502 / 503 / 504 for a
/// few seconds then), instead of showing "Server error" at once. Only for
/// GET: sending anything else twice could do it twice.
class RetryInterceptor extends Interceptor {
  RetryInterceptor(
    this._dio, {
    this.waits = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 3),
    ],
  });

  final Dio _dio;

  /// How long to wait before each new try.
  final List<Duration> waits;

  static const String _triesKey = 'retries';

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final tries = options.extra[_triesKey] as int? ?? 0;
    final restarting = const {502, 503, 504}.contains(err.response?.statusCode);
    if (options.method != 'GET' || !restarting || tries >= waits.length) {
      return handler.next(err);
    }
    await Future<void>.delayed(waits[tries]);
    options.extra[_triesKey] = tries + 1;
    try {
      handler.resolve(await _dio.fetch<dynamic>(options));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}

/// Converts every [DioException] into an [ApiException].
class ErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    handler.next(err.copyWith(error: _toApiException(err)));
  }

  static ApiException _toApiException(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return ApiException(
          AppStrings.networkTimeout,
          type: ApiErrorType.timeout,
        );
      case DioExceptionType.connectionError:
        return ApiException(
          AppStrings.noInternetConnection,
          type: ApiErrorType.noConnection,
        );
      case DioExceptionType.cancel:
        return ApiException(
          AppStrings.requestCancelled,
          type: ApiErrorType.cancelled,
        );
      case DioExceptionType.badResponse:
        return _fromStatus(e.response);
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return ApiException(AppStrings.somethingWentWrong);
    }
  }

  static ApiException _fromStatus(Response<dynamic>? response) {
    final status = response?.statusCode;
    final serverMessage = _extractMessage(response?.data);

    if (status == 401) {
      return ApiException(
        serverMessage ?? AppStrings.sessionExpired,
        type: ApiErrorType.unauthorized,
        statusCode: status,
      );
    }
    if (status == 422) {
      return ApiException(
        serverMessage ?? AppStrings.imageNotAllowed,
        type: ApiErrorType.client,
        statusCode: status,
      );
    }
    if (status == 429) {
      return ApiException(
        serverMessage ?? AppStrings.serverBusyRetryLater,
        type: ApiErrorType.client,
        statusCode: status,
      );
    }
    if (status != null && status >= 500) {
      return ApiException(
        AppStrings.serverError,
        type: ApiErrorType.server,
        statusCode: status,
      );
    }
    return ApiException(
      serverMessage ?? AppStrings.requestFailed(status),
      type: ApiErrorType.client,
      statusCode: status,
    );
  }

  static String? _extractMessage(Object? data) {
    if (data is Map) {
      final value = data['message'] ?? data['error'];
      if (value is String && value.trim().isNotEmpty) return value;
    }
    return null;
  }
}
