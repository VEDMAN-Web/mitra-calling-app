import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/interceptors.dart';

/// Answers every request with [status] and [body], without a network.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Object body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  late List<String> logs;
  late DebugPrintCallback original;

  setUp(() {
    logs = [];
    original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => logs.add('$message');
  });
  tearDown(() => debugPrint = original);

  Dio dioWith(int status, Object body) =>
      Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..httpClientAdapter = _FakeAdapter(status, body)
        ..interceptors.add(DebugLogInterceptor());

  const secret = 'super-secret-token-123';

  test('Video API: labelled request and full response, token masked', () async {
    final dio = dioWith(200, {
      '_id': 'p1',
      'video': {'url': 'https://cdn.test/p1.mp4'},
    });
    await dio.get(
      '/api/discover/p1/videos',
      options: Options(headers: {'Authorization': 'Bearer $secret'}),
    );
    final out = logs.join('\n');
    expect(logs.every((l) => l.startsWith('[VIDEO API] ')), isTrue);
    expect(out, contains('--> GET https://api.test/api/discover/p1/videos'));
    expect(out, contains('"Authorization": "***"'));
    expect(out, contains('<-- 200'));
    expect(out, contains('https://cdn.test/p1.mp4'));
    expect(out, isNot(contains(secret)));
  });

  test('Discover API: query parameters are logged', () async {
    final dio = dioWith(200, {'profiles': [], 'token': secret});
    await dio.get(
      '/api/discover',
      queryParameters: {'limit': 10, 'isVip': false},
    );
    final out = logs.join('\n');
    expect(logs.every((l) => l.startsWith('[DISCOVER API] ')), isTrue);
    expect(out, contains('"limit": 10'));
    expect(out, contains('"isVip": false'));
    // A token inside a response body is masked as before.
    expect(out, isNot(contains(secret)));
  });

  test('Call Log API: body logged; a failure logs the error details', () async {
    final dio = dioWith(500, {'message': 'Database down'});
    await expectLater(
      dio.post(
        '/api/chats/p1/call-log',
        data: {'status': 'answer', 'durationSeconds': 12},
      ),
      throwsA(isA<DioException>()),
    );
    final out = logs.join('\n');
    expect(logs.every((l) => l.startsWith('[CALL LOG API] ')), isTrue);
    expect(out, contains('--> POST https://api.test/api/chats/p1/call-log'));
    expect(out, contains('"durationSeconds": 12'));
    expect(out, contains('ERROR 500'));
    expect(out, contains('Type: badResponse'));
    expect(out, contains('Database down'));
  });

  test('other APIs keep the short [API] log', () async {
    final dio = dioWith(200, {'balance': 5});
    await dio.get('/api/coins/balance');
    expect(logs.first, '[API] --> GET https://api.test/api/coins/balance');
  });

  test('a very long response is printed in full, in pieces', () async {
    final long = 'x' * 2500;
    final dio = dioWith(200, {'_id': 'p1', 'note': long});
    await dio.get('/api/discover/p1/videos');
    final pieces = logs.map((l) => l.substring('[VIDEO API] '.length)).join();
    expect(pieces, contains(long));
    expect(logs.every((l) => l.length <= 800 + '[VIDEO API] '.length), isTrue);
  });
}
