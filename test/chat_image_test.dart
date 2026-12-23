import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/config/splash_duration.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/network/api_exception.dart';
import 'package:mitra_partner_app/core/network/socket_events.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/core/theme/app_theme.dart';
import 'package:mitra_partner_app/core/widgets/avatars.dart';
import 'package:mitra_partner_app/data/models/call_record.dart';
import 'package:mitra_partner_app/data/models/chat_models.dart';
import 'package:mitra_partner_app/data/repositories/chat_repository.dart';
import 'package:mitra_partner_app/features/home/view/home_screen.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_socket.dart';

const _rahul = ChatPreview(
  id: 'c1',
  name: 'Rahul',
  lastMessage: 'Are you free for a video call?',
  time: '',
);

const _photoUrl = 'https://host/uploads/chat/1796200005000-987654321.jpg';

Map<String, dynamic> _imageMessage({
  String id = 'img1',
  String senderRole = 'partner',
}) => {
  '_id': id,
  'conversationId': 'c1',
  'senderRole': senderRole,
  'type': 'image',
  'imageUrl': _photoUrl,
  'createdAt': DateTime.now().toUtc().toIso8601String(),
};

/// The server's `201` reply to the image upload.
FakeReply _uploadReply(RequestOptions _) => FakeReply({
  'conversationId': 'c1',
  'message': _imageMessage(),
}, status: 201);

File _fileOfSize(int bytes) {
  final dir = Directory.systemTemp.createTempSync('mitra_chat_image');
  addTearDown(() => dir.deleteSync(recursive: true));
  return File('${dir.path}/photo.jpg')..writeAsBytesSync(List.filled(bytes, 7));
}

Widget _harness(
  AppDependencies deps,
  String route,
  Object? args,
) => MultiRepositoryProvider(
  providers: [
    RepositoryProvider.value(value: deps.auth),
    RepositoryProvider.value(value: deps.partners),
    RepositoryProvider.value(value: deps.chats),
    RepositoryProvider.value(value: deps.wallet),
    RepositoryProvider.value(value: deps.mediaPicker),
    RepositoryProvider.value(value: const SplashDuration(Duration(hours: 1))),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    onGenerateRoute: AppRouter.onGenerateRoute,
    onGenerateInitialRoutes: (_) => [
      AppRouter.onGenerateRoute(RouteSettings(name: route, arguments: args)),
    ],
  ),
);

void _size(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// A fixed number of pumps instead of pumpAndSettle: once an image
/// bubble is on screen, Image.network's indeterminate loading spinner
/// never finishes in a test, so pumpAndSettle would hang.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _teardown(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(hours: 2));
}

void main() {
  group('sending an image (REST)', () {
    test(
      'posts multipart field "image" and parses the saved message',
      () async {
        final api = FakeApi()
          ..routes['POST /partners/chats/c1/messages/image'] = _uploadReply;
        final deps = await fakeDependencies(api);
        final file = _fileOfSize(1024);

        final message = await deps.chats.sendImage('c1', file.path);

        final request = api.requests.singleWhere(
          (r) => r.path == '/partners/chats/c1/messages/image',
        );
        expect(request.method, 'POST');
        expect(request.headers['Authorization'], 'Bearer test-token');
        final form = request.data as FormData;
        expect(form.files.single.key, 'image');
        expect(message.isImage, isTrue);
        expect(message.imageUrl, _photoUrl);
        expect(message.isMine, isTrue);
        expect(message.conversationId, 'c1');
        expect(message.previewText, AppStrings.imageMessagePreview);
      },
    );

    test(
      'accepts up to default 3MB and refuses anything bigger without uploading',
      () async {
        final api = FakeApi()
          ..routes['POST /partners/chats/c1/messages/image'] = _uploadReply;
        final deps = await fakeDependencies(api);

        expect(deps.chats.maxImageMb, 3);
        await deps.chats.sendImage(
          'c1',
          _fileOfSize(deps.chats.maxImageBytes).path,
        );
        expect(api.paths('POST'), hasLength(1));

        await expectLater(
          deps.chats.sendImage(
            'c1',
            _fileOfSize(deps.chats.maxImageBytes + 1).path,
          ),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              AppStrings.imageTooLarge(3),
            ),
          ),
        );
        // Still just the one upload.
        expect(api.paths('POST'), hasLength(1));
      },
    );

    test(
      'reads dynamic maxImageMb from GET /partners/chats and updates client check',
      () async {
        final api = FakeApi();
        api.routes['GET /partners/chats'] = (_) => const FakeReply({
          'page': 1,
          'limit': 10,
          'total': 0,
          'maxImageMb': 5,
          'conversations': <Map<String, dynamic>>[],
        });
        api.routes['POST /partners/chats/c1/messages/image'] = _uploadReply;
        final deps = await fakeDependencies(api);

        await deps.chats.fetchChats();
        expect(deps.chats.maxImageMb, 5);
        expect(deps.chats.maxImageBytes, 5 * 1024 * 1024);

        // A 4MB file succeeds once server increases limit to 5 MB.
        await deps.chats.sendImage('c1', _fileOfSize(4 * 1024 * 1024).path);
        expect(api.paths('POST'), hasLength(1));

        // Admin lowers limit to 1 MB -> next fetchChats reflects 1 MB.
        api.routes['GET /partners/chats'] = (_) => const FakeReply({
          'page': 1,
          'limit': 10,
          'total': 0,
          'maxImageMb': 1,
          'conversations': <Map<String, dynamic>>[],
        });
        await deps.chats.fetchChats();
        expect(deps.chats.maxImageMb, 1);

        await expectLater(
          deps.chats.sendImage('c1', _fileOfSize(2 * 1024 * 1024).path),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              AppStrings.imageTooLarge(1),
            ),
          ),
        );
        // Still just the 1 earlier upload.
        expect(api.paths('POST'), hasLength(1));
      },
    );

    test('a missing file fails cleanly', () async {
      final deps = await fakeDependencies(FakeApi());
      await expectLater(
        deps.chats.sendImage('c1', '/nope/missing.jpg'),
        throwsA(isA<ApiException>()),
      );
    });

    for (final (status, message) in [
      (400, 'image must be an image file'),
      (400, 'Image size must not exceed 3 MB'),
      (400, 'File is too large'),
      (400, 'image file is required'),
      (403, 'Not a participant of this conversation'),
    ]) {
      test('server $status "$message" is passed on', () async {
        final api = FakeApi()
          ..routes['POST /partners/chats/c1/messages/image'] = (_) =>
              FakeReply({'message': message}, status: status);
        final deps = await fakeDependencies(api);
        await expectLater(
          deps.chats.sendImage('c1', _fileOfSize(64).path),
          throwsA(
            isA<ApiException>().having((e) => e.message, 'message', message),
          ),
        );
      });
    }
  });

  group('image messages in data', () {
    test('history, message:new and the send reply share one shape', () {
      final fromHistory = ChatMessage.fromJson(
        _imageMessage(senderRole: 'user'),
      );
      expect(fromHistory.isImage, isTrue);
      expect(fromHistory.isMine, isFalse);
      expect(fromHistory.text, isEmpty);

      final live = IncomingChatMessage.tryParse({
        'conversationId': 'c1',
        'message': _imageMessage(),
      })!;
      expect(live.message.imageUrl, _photoUrl);

      // Text and call messages are unaffected.
      expect(
        ChatMessage.fromJson({
          '_id': 't',
          'senderRole': 'user',
          'type': 'text',
          'text': 'hi',
        }).isImage,
        isFalse,
      );
    });

    test('chat list rows show a photo label for an image last message', () {
      final row = ChatPreview.fromJson({
        '_id': 'c9',
        'user': {'_id': 'u9', 'name': 'Meera'},
        'lastMessage': {'type': 'image', 'imageUrl': _photoUrl},
      });
      expect(row.lastMessage, AppStrings.imageMessagePreview);
    });

    test('a chat row shows the name from "other", falling back if blank', () {
      expect(
        ChatPreview.fromJson({
          '_id': 'c1',
          'other': {'_id': 'u1', 'name': 'Anjali'},
        }).name,
        'Anjali',
      );
      expect(
        ChatPreview.fromJson({
          '_id': 'c1',
          'other': {'_id': 'u1', 'name': '  '},
        }).name,
        'User',
      );
      expect(
        ChatPreview.fromJson({
          '_id': 'c1',
          'other': {'_id': 'u1'},
        }).name,
        'User',
      );
    });
  });

  group('chat screen', () {
    testWidgets('an image from message:new shows in the bubble, once', (
      tester,
    ) async {
      _size(tester);
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();

      final event = {
        'conversationId': 'c1',
        'message': _imageMessage(id: 'live-img', senderRole: 'user'),
      };
      socket.serverEmit(SocketEvents.messageNew, event);
      socket.serverEmit(SocketEvents.messageNew, event);
      await _settle(tester);
      expect(
        find.byKey(const ValueKey('image-message-live-img')),
        findsOneWidget,
      );
      await _teardown(tester);
    });

    testWidgets('the + button picks a photo and sends it', (tester) async {
      _size(tester);
      final api = FakeApi()
        ..routes['POST /partners/chats/c1/messages/image'] = _uploadReply;
      final photo = _fileOfSize(2048);
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(
        api,
        socket: socket,
        imagePath: photo.path,
      );
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('attach-image')));
      await tester.pumpAndSettle();
      // Dart ties an async call's real file I/O to whichever zone was
      // active when it started, so the tap that starts the upload (closing
      // the sheet, picking the photo, posting the multipart body) has to
      // run inside this one real (non-fake-clock) zone, together with the
      // frame pumps that let the sheet's exit animation actually finish.
      await tester.runAsync(() async {
        await tester.tap(find.text('Choose from gallery'));
        // Pumps the dismiss animation, then keeps the real event loop
        // turning (via the delays) long enough for the request to round
        // trip and the bloc to emit the saved message.
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await _settle(tester);

      expect(api.paths('POST'), contains('/partners/chats/c1/messages/image'));
      expect(find.byKey(const ValueKey('image-message-img1')), findsOneWidget);

      // The echo over the socket doesn't add a second copy.
      socket.serverEmit(SocketEvents.messageNew, {
        'conversationId': 'c1',
        'message': _imageMessage(),
      });
      await _settle(tester);
      expect(find.byKey(const ValueKey('image-message-img1')), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('a refused upload shows why and the + works again', (
      tester,
    ) async {
      _size(tester);
      final api = FakeApi()
        ..routes['POST /partners/chats/c1/messages/image'] = (_) =>
            const FakeReply({
              'message': 'image must be an image file',
            }, status: 400);
      final photo = _fileOfSize(2048);
      final deps = await fakeDependencies(api, imagePath: photo.path);
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('attach-image')));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Choose from gallery'));
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await _settle(tester);

      expect(find.text('image must be an image file'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('an oversized photo is refused before uploading', (
      tester,
    ) async {
      _size(tester);
      final api = FakeApi();
      final deps = await fakeDependencies(
        api,
        imagePath: _fileOfSize(ChatRepository.defaultMaxImageMb.toInt() * 1024 * 1024 + 10).path,
      );
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('attach-image')));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Choose from gallery'));
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await _settle(tester);

      expect(find.text(AppStrings.imageTooLarge(3)), findsOneWidget);
      expect(
        api.paths('POST'),
        isNot(contains('/partners/chats/c1/messages/image')),
      );
      await _teardown(tester);
    });

    testWidgets('cancelling the picker sends nothing', (tester) async {
      _size(tester);
      final api = FakeApi();
      final deps = await fakeDependencies(api);
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('attach-image')));
      await tester.pumpAndSettle();
      // Dismiss the camera/gallery sheet.
      await tester.tapAt(const Offset(200, 60));
      await tester.pumpAndSettle();
      expect(
        api.paths('POST'),
        isNot(contains('/partners/chats/c1/messages/image')),
      );
      await _teardown(tester);
    });
  });

  group('chat list', () {
    testWidgets('an incoming image shows a photo label on the row', (
      tester,
    ) async {
      _size(tester);
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(
        _harness(deps, AppRoutes.home, HomeTab.chats.index),
      );
      await tester.pumpAndSettle();

      socket.serverEmit(SocketEvents.messageNew, {
        'conversationId': 'c2',
        'message': {
          ..._imageMessage(id: 'k-img', senderRole: 'user'),
          'conversationId': 'c2',
        },
      });
      await _settle(tester);
      expect(find.text(AppStrings.imageMessagePreview), findsOneWidget);
      await _teardown(tester);
    });
  });

  group('chat user avatar', () {
    test('ChatPreview & CallRecord parse user avatar fields and preserve across live messages', () {
      final preview = ChatPreview.fromJson({
        '_id': 'c1',
        'user': {
          '_id': 'u1',
          'name': 'Rahul',
          'avatarUrl': 'https://host/avatars/rahul.jpg',
        },
        'lastMessage': {'text': 'Hi'},
      });
      expect(preview.avatarUrl, 'https://host/avatars/rahul.jpg');

      final updated = preview.withMessage(
        const ChatMessage(text: 'New', time: '12:00', isMine: false),
        countUnread: true,
      );
      expect(updated.avatarUrl, 'https://host/avatars/rahul.jpg');

      final fromPhotoUrl = ChatPreview.fromJson({
        '_id': 'c2',
        'other': {'_id': 'u2', 'name': 'Karan', 'photoUrl': '/uploads/u2.jpg'},
      });
      expect(fromPhotoUrl.avatarUrl, '/uploads/u2.jpg');
      expect(RingAvatar.resolveUrl('/uploads/u2.jpg'), endsWith('/uploads/u2.jpg'));

      final call = CallRecord.fromJson({
        '_id': 'call1',
        'caller': {'_id': 'u1', 'name': 'Rahul', 'avatar': 'https://host/a.jpg'},
        'status': 'completed',
      });
      expect(call.callerAvatarUrl, 'https://host/a.jpg');
    });

    testWidgets('ChatsScreen and ChatDetailsScreen render user profile image when avatarUrl is present', (
      tester,
    ) async {
      _size(tester);
      final api = FakeApi();
      api.routes['GET /partners/chats'] = (_) => const FakeReply({
        'page': 1,
        'limit': 10,
        'total': 1,
        'maxImageMb': 3,
        'conversations': [
          {
            '_id': 'c1',
            'user': {
              '_id': 'u1',
              'name': 'Rahul',
              'avatarUrl': 'https://host/avatars/rahul.jpg',
              'isOnline': true,
            },
            'lastMessage': {'text': 'Hello!'},
            'unreadCount': 1,
          },
        ],
      });
      final deps = await fakeDependencies(api);
      await tester.pumpWidget(
        _harness(deps, AppRoutes.home, HomeTab.chats.index),
      );
      await _settle(tester);

      final listAvatar = tester.widget<LetterAvatar>(find.byType(LetterAvatar).first);
      expect(listAvatar.imageUrl, 'https://host/avatars/rahul.jpg');
      expect(find.byType(Image), findsWidgets);

      await tester.tap(find.text('Rahul'));
      await _settle(tester);

      final headerAvatar = tester.widget<LetterAvatar>(
        find.descendant(
          of: find.byType(Scaffold),
          matching: find.byType(LetterAvatar),
        ).first,
      );
      expect(headerAvatar.imageUrl, 'https://host/avatars/rahul.jpg');
      await _teardown(tester);
    });
  });
}
