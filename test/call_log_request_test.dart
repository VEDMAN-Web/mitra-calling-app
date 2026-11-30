import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';

class _Api extends Fake implements ApiService {
  final List<(String, Object?)> posts = [];

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    posts.add((path, data));
    return const ApiResponse(statusCode: 200, data: {});
  }
}

void main() {
  test(
    'call-log body carries status, callerRole and durationSeconds',
    () async {
      final api = _Api();
      final repo = DiscoverRepository(apiService: api);
      await repo.logCall(
        'p1',
        status: CallLogStatus.answer,
        callerRole: CallerRole.user,
        durationSeconds: 7,
      );
      await repo.logCall(
        'p2',
        status: CallLogStatus.reject,
        callerRole: CallerRole.partner,
        durationSeconds: 0,
      );
      expect(api.posts.map((p) => p.$1), [
        '/api/chats/p1/call-log',
        '/api/chats/p2/call-log',
      ]);
      expect(api.posts[0].$2, {
        'status': 'answer',
        'callerRole': 'user',
        'durationSeconds': 7,
      });
      expect(api.posts[1].$2, {
        'status': 'reject',
        'callerRole': 'partner',
        'durationSeconds': 0,
      });
    },
  );
}
