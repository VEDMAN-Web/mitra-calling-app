import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/data/models/chat_message.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';

/// Answers `.../messages/image`; records the path and multipart options.
class _Api extends Fake implements ApiService {
  final List<(String, FormData, Options?)> posts = [];
  ApiException? error;
  Map<String, dynamic>? response;

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    posts.add((path, data! as FormData, options));
    final e = error;
    if (e != null) throw e;
    return ApiResponse(statusCode: 201, data: response);
  }
}

void main() {
  late _Api api;
  late ChatRepository repo;
  late File imageFile;

  setUp(() {
    api = _Api();
    repo = ChatRepository(apiService: api);
    imageFile = File('${Directory.systemTemp.path}/mitra_chat_image_test.png')
      ..writeAsBytesSync([137, 80, 78, 71, 13, 10, 26, 10]);
  });

  tearDown(() {
    try {
      imageFile.deleteSync();
    } on FileSystemException {
      // Still open on Windows; the OS temp folder cleans it up.
    }
  });

  test(
    'POST /api/chats/{id}/messages/image, multipart, field "image"',
    () async {
      api.response = {
        'conversationId': 'conv1',
        'message': {
          '_id': 'm1',
          'conversationId': 'conv1',
          'senderRole': 'user',
          'type': 'image',
          'imageUrl':
              'https://rm8gcwsk-5000.inc1.devtunnels.ms/uploads/chat/1.jpg',
          'createdAt': '2026-12-02T09:50:00.000Z',
        },
      };
      final saved = await repo.sendImageMessage(
        conversationId: 'conv1',
        imagePath: imageFile.path,
      );
      expect(api.posts.single.$1, '/api/chats/conv1/messages/image');
      expect(
        api.posts.single.$3?.contentType,
        Headers.multipartFormDataContentType,
      );
      final form = api.posts.single.$2;
      expect(form.files, hasLength(1));
      expect(form.files.single.key, 'image');
      expect(form.files.single.value.filename, 'mitra_chat_image_test.png');
      expect(saved.id, 'm1');
      expect(saved.type, ChatMessageType.image);
      expect(saved.fromMe, isTrue);
      expect(
        saved.imageUrl,
        'https://rm8gcwsk-5000.inc1.devtunnels.ms/uploads/chat/1.jpg',
      );
    },
  );

  test('a conversation id with special characters is URL-encoded', () async {
    api.response = {
      'conversationId': 'a b',
      'message': {'_id': 'm1', 'senderRole': 'user', 'type': 'image'},
    };
    await repo.sendImageMessage(
      conversationId: 'a b',
      imagePath: imageFile.path,
    );
    expect(api.posts.single.$1, '/api/chats/a%20b/messages/image');
  });

  test('server errors (oversized, not an image, not a participant) carry '
      'the message through', () async {
    for (final e in [
      const ApiException('image file is required', statusCode: 400),
      const ApiException('image must be an image file', statusCode: 400),
      const ApiException('File is too large', statusCode: 400),
      const ApiException(
        'Not a participant of this conversation',
        statusCode: 403,
      ),
    ]) {
      api.error = e;
      await expectLater(
        repo.sendImageMessage(
          conversationId: 'conv1',
          imagePath: imageFile.path,
        ),
        throwsA(
          isA<ApiException>().having((x) => x.message, 'message', e.message),
        ),
      );
    }
  });

  test('an unexpected response shape throws a parsing error', () async {
    api.response = {'conversationId': 'conv1'}; // no "message"
    await expectLater(
      repo.sendImageMessage(conversationId: 'conv1', imagePath: imageFile.path),
      throwsA(
        isA<ApiException>().having((e) => e.type, 'type', ApiErrorType.parsing),
      ),
    );
  });
}
