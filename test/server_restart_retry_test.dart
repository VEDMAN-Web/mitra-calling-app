import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/interceptors.dart';

/// Answers with [statuses], one per request; the last one repeats.
class _Server implements HttpClientAdapter {
  _Server(this.statuses);

  final List<int> statuses;
  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final status = statuses[requests.clamp(0, statuses.length - 1)];
    requests++;
    return ResponseBody.fromString(
      '{"ok": true}',
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(_Server server) {
  final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
    ..httpClientAdapter = server;
  dio.interceptors.addAll([
    RetryInterceptor(dio, waits: const [Duration.zero, Duration.zero]),
    ErrorInterceptor(),
  ]);
  return dio;
}

void main() {
  test('a GET during a server restart is asked again until it works', () async {
    final server = _Server([502, 503, 200]);
    final response = await _dio(server).get<dynamic>('/api/chats');
    expect(response.data, {'ok': true});
    expect(server.requests, 3);
  });

  test('gives up after the last try with the usual error', () async {
    final server = _Server([502]);
    await expectLater(
      _dio(server).get<dynamic>('/api/chats'),
      throwsA(
        isA<DioException>().having(
          (e) => (e.error as ApiException).statusCode,
          'status',
          502,
        ),
      ),
    );
    expect(server.requests, 3);
  });

  test('a POST and a real error are never sent twice', () async {
    final post = _Server([502]);
    await expectLater(
      _dio(post).post<dynamic>('/api/calls'),
      throwsA(isA<DioException>()),
    );
    expect(post.requests, 1);

    final failing = _Server([500]);
    await expectLater(
      _dio(failing).get<dynamic>('/api/chats'),
      throwsA(isA<DioException>()),
    );
    expect(failing.requests, 1);
  });
}
