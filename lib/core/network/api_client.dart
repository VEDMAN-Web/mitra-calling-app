import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../storage/session_storage.dart';
import 'api_config.dart';
import 'api_exception.dart';
import 'auth_interceptor.dart';

/// A file to send in a multipart request.
class UploadFile {
  const UploadFile({
    required this.field,
    required this.path,
    this.filename,
    this.contentType,
  });

  /// Form field name, e.g. `avatar` or `idImage`.
  final String field;
  final String path;
  final String? filename;

  /// Explicit MIME type, for when it can't be inferred from the file name.
  final String? contentType;
}

/// The single HTTP entry point for the app.
///
/// Every method returns the decoded response body and throws [ApiException]
/// on failure, so callers never deal with Dio types.
class ApiClient {
  ApiClient({
    required SessionStorage storage,
    Dio? dio,
    void Function()? onUnauthorized,
    bool logRequests = kDebugMode,
  }) : _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = ApiConfig.baseUrl
      ..connectTimeout = ApiConfig.connectTimeout
      ..receiveTimeout = ApiConfig.receiveTimeout
      ..sendTimeout = ApiConfig.sendTimeout
      ..responseType = ResponseType.json
      ..headers['Accept'] = 'application/json';
    _dio.interceptors.add(
      AuthInterceptor(
        storage: storage,
        onUnauthorized: () {
          if (!_unauthorized.isClosed) _unauthorized.add(null);
          onUnauthorized?.call();
        },
      ),
    );
    if (logRequests) {
      _dio.interceptors.add(
        LogInterceptor(requestBody: true, responseBody: true, logPrint: _log),
      );
    }
  }

  final Dio _dio;
  final StreamController<void> _unauthorized = StreamController.broadcast();

  /// Fires when an authenticated request was rejected with 401 and the
  /// session has been cleared.
  Stream<void> get onUnauthorized => _unauthorized.stream;

  static void _log(Object line) => debugPrint('[api] $line');

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    bool auth = true,
  }) => _send(
    () => _dio.get<dynamic>(
      path,
      queryParameters: _clean(query),
      options: _options(auth),
    ),
  );

  Future<dynamic> post(
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    bool auth = true,
  }) => _send(
    () => _dio.post<dynamic>(
      path,
      data: data,
      queryParameters: _clean(query),
      options: _options(auth),
    ),
  );

  Future<dynamic> put(String path, {Object? data, bool auth = true}) =>
      _send(() => _dio.put<dynamic>(path, data: data, options: _options(auth)));

  Future<dynamic> patch(String path, {Object? data, bool auth = true}) => _send(
    () => _dio.patch<dynamic>(path, data: data, options: _options(auth)),
  );

  Future<dynamic> delete(String path, {Object? data, bool auth = true}) =>
      _send(
        () => _dio.delete<dynamic>(path, data: data, options: _options(auth)),
      );

  /// Sends `multipart/form-data`. List values are sent as repeated fields.
  Future<dynamic> multipart(
    String path, {
    String method = 'POST',
    Map<String, dynamic> fields = const {},
    List<UploadFile> files = const [],
    bool auth = true,
    ProgressCallback? onSendProgress,
    Duration? sendTimeout,
    Duration? receiveTimeout,
  }) async {
    final form = FormData();
    fields.forEach((key, value) {
      if (value == null) return;
      if (value is Iterable) {
        for (final v in value) {
          form.fields.add(MapEntry(key, '$v'));
        }
      } else {
        form.fields.add(MapEntry(key, '$value'));
      }
    });
    for (final file in files) {
      form.files.add(
        MapEntry(
          file.field,
          await MultipartFile.fromFile(
            file.path,
            filename: file.filename,
            contentType: file.contentType == null
                ? null
                : DioMediaType.parse(file.contentType!),
          ),
        ),
      );
    }
    return _send(
      () => _dio.request<dynamic>(
        path,
        data: form,
        options: _options(auth).copyWith(
          method: method,
          sendTimeout: sendTimeout,
          receiveTimeout: receiveTimeout,
        ),
        onSendProgress: onSendProgress,
      ),
    );
  }

  Options _options(bool auth) =>
      Options(extra: {AuthInterceptor.skipAuth: !auth});

  Map<String, dynamic>? _clean(Map<String, dynamic>? query) =>
      query == null ? null : (Map.of(query)..removeWhere((_, v) => v == null));

  Future<dynamic> _send(Future<Response<dynamic>> Function() request) async {
    try {
      final response = await request();
      return response.data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(ApiException.messageOf(e));
    }
  }

  void dispose() => _unauthorized.close();
}
