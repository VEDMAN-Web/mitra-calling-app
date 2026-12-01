import 'package:dio/dio.dart';

import '../storage/session_storage.dart';

/// Attaches the Bearer token and ends the session when the server rejects it.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required SessionStorage storage,
    required this.onUnauthorized,
  }) : _storage = storage; // ignore: prefer_initializing_formals

  /// Set `extra: {AuthInterceptor.skipAuth: true}` on public calls (login).
  static const String skipAuth = 'skipAuth';

  final SessionStorage _storage;

  /// Called once the stored session has been cleared after a 401.
  final void Function() onUnauthorized;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _storage.token;
    if (options.extra[skipAuth] != true && token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final sentToken = err.requestOptions.headers.containsKey('Authorization');
    if (err.response?.statusCode == 401 && sentToken && _storage.hasSession) {
      await _storage.clear();
      onUnauthorized();
    }
    handler.next(err);
  }
}
