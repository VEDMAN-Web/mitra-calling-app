import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';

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
  test('POST /api/chats/message body: partnerId, message, chatRole', () async {
    final api = _Api();
    await ChatRepository(apiService: api)
        .sendPartnerMessage(partnerId: 'p42', message: 'Hello, kaise ho?');
    expect(api.posts.single.$1, '/api/chats/message');
    expect(api.posts.single.$2, {
      'partnerId': 'p42',
      'message': 'Hello, kaise ho?',
      'chatRole': 'partner',
    });
  });
}
