import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'api_config.dart';
import 'interceptors.dart';
import 'token_manager.dart';

/// Builds the configured [Dio] instance used by the whole app.
class DioClient {
  DioClient({required TokenManager tokenManager, VoidCallback? onUnauthorized})
    : dio = Dio(
        BaseOptions(
          baseUrl: ApiConfig.baseUrl,
          connectTimeout: ApiConfig.connectTimeout,
          sendTimeout: ApiConfig.sendTimeout,
          receiveTimeout: ApiConfig.receiveTimeout,
          headers: ApiConfig.defaultHeaders,
          responseType: ResponseType.json,
        ),
      ) {
    dio.interceptors.addAll([
      AuthInterceptor(tokenManager),
      UnauthorizedInterceptor(tokenManager, onUnauthorized: onUnauthorized),
      RetryInterceptor(dio),
      ErrorInterceptor(),
      if (kDebugMode) DebugLogInterceptor(),
    ]);
  }

  final Dio dio;
}
