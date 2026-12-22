import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/media/image_picker_service.dart';
import 'package:mitra_user_app/core/network/api_config.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/interceptors.dart';
import 'package:mitra_user_app/data/models/update_profile_request.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';
import 'package:mitra_user_app/data/repositories/profile_repository.dart';
import 'package:mitra_user_app/features/chat_details/bloc/chat_details_bloc.dart';
import 'package:mitra_user_app/features/edit_profile/bloc/edit_profile_bloc.dart';

class _FakeApi extends Fake implements ApiService {
  final List<(String, Options?)> calls = [];
  ApiException? error;

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    return const ApiResponse(statusCode: 200, data: {'messages': []});
  }

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    calls.add((path, options));
    if (error != null) throw error!;
    return const ApiResponse(
      statusCode: 201,
      data: {
        'conversationId': 'c1',
        'message': {
          '_id': 'm1',
          'conversationId': 'c1',
          'senderRole': 'user',
          'type': 'image',
          'imageUrl': '/uploads/ok.jpg',
        },
      },
    );
  }

  @override
  Future<ApiResponse<dynamic>> patch(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    calls.add((path, options));
    if (error != null) throw error!;
    return const ApiResponse(
      statusCode: 200,
      data: {
        'user': {'_id': 'u1', 'name': 'User', 'isGuest': false},
      },
    );
  }
}

class _FakePicker extends ImagePickerService {
  _FakePicker(this.path);
  final String path;

  @override
  Future<String?> pickFromGallery() async => path;
}

class _CaptureHandler extends ErrorInterceptorHandler {
  DioException? captured;

  @override
  void next(DioException err) {
    captured = err;
  }
}

void main() {
  late File imageFile;

  setUp(() {
    imageFile = File('${Directory.systemTemp.path}/mitra_18plus_test.png')
      ..writeAsBytesSync([137, 80, 78, 71, 13, 10, 26, 10]);
  });

  tearDown(() {
    try {
      imageFile.deleteSync();
    } on FileSystemException {
      // Ignored on Windows.
    }
  });

  test('upload endpoints configure >= 60s send and receive timeouts', () async {
    final api = _FakeApi();
    final chats = ChatRepository(apiService: api);
    final profiles = ProfileRepository(apiService: api);

    await chats.sendImageMessage(
      conversationId: 'c1',
      imagePath: imageFile.path,
    );
    await profiles.updateProfile(
      UpdateProfileRequest(name: 'User', imagePath: imageFile.path),
    );

    expect(api.calls.length, 2);
    for (final call in api.calls) {
      expect(
        call.$2?.sendTimeout,
        greaterThanOrEqualTo(const Duration(seconds: 60)),
      );
      expect(
        call.$2?.receiveTimeout,
        greaterThanOrEqualTo(const Duration(seconds: 60)),
      );
      expect(call.$2?.sendTimeout, ApiConfig.uploadTimeout);
    }
  });

  test('ErrorInterceptor maps HTTP 422 cleanly without generic fallback', () {
    final interceptor = ErrorInterceptor();
    final req = RequestOptions(path: '/api/chats/c1/messages/image');
    final handlerWithMsg = _CaptureHandler();
    interceptor.onError(
      DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req,
          statusCode: 422,
          data: {
            'message':
                'This image is not allowed because it looks like explicit (18+) content',
          },
        ),
      ),
      handlerWithMsg,
    );

    final err1 = handlerWithMsg.captured!.error! as ApiException;
    expect(err1.statusCode, 422);
    expect(err1.type, ApiErrorType.client);
    expect(
      err1.message,
      'This image is not allowed because it looks like explicit (18+) content',
    );

    final handlerNoMsg = _CaptureHandler();
    interceptor.onError(
      DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: req, statusCode: 422, data: const {}),
      ),
      handlerNoMsg,
    );
    final err2 = handlerNoMsg.captured!.error! as ApiException;
    expect(err2.statusCode, 422);
    expect(
      err2.message,
      'This photo is not allowed. Please choose another photo.',
    );
  });

  test('ChatDetailsBloc on 422 shows rejection error, adds no failed bubble, and does not retry', () async {
    final api = _FakeApi()
      ..error = const ApiException(
        'This image is not allowed because it looks like explicit (18+) content',
        type: ApiErrorType.client,
        statusCode: 422,
      );
    final repo = ChatRepository(apiService: api);
    final bloc = ChatDetailsBloc(
      repository: repo,
      conversationId: 'c1',
      partnerId: 'p1',
    );
    addTearDown(bloc.close);

    bloc.add(const ChatDetailsLoaded());
    await Future<void>.delayed(Duration.zero);

    bloc.add(ChatDetailsImageSent(imageFile.path));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(api.calls.length, 1);
    expect(bloc.state.messages, isEmpty);
    expect(bloc.state.isSendingImage, isFalse);
    expect(
      bloc.state.sendError,
      'This image is not allowed because it looks like explicit (18+) content',
    );
  });

  test('EditProfileBloc on 422 clears rejected photo to keep old photo and does not retry', () async {
    final api = _FakeApi()
      ..error = const ApiException(
        'This image is not allowed because it looks like explicit (18+) content',
        type: ApiErrorType.client,
        statusCode: 422,
      );
    final bloc = EditProfileBloc(
      repository: ProfileRepository(apiService: api),
      imagePicker: _FakePicker(imageFile.path),
    );
    addTearDown(bloc.close);

    bloc.add(const EditProfilePhotoPressed());
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.pickedImagePath, imageFile.path);

    bloc.add(const EditProfileSubmitted(name: 'User', age: 25));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(api.calls.length, 1);
    expect(bloc.state.status, EditProfileStatus.failure);
    expect(bloc.state.pickedImagePath, isNull);
    expect(
      bloc.state.errorMessage,
      'This image is not allowed because it looks like explicit (18+) content',
    );
  });
}
