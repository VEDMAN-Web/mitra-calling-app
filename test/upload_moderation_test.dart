import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/config/splash_duration.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/network/api_config.dart';
import 'package:mitra_partner_app/core/network/api_exception.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/core/theme/app_theme.dart';
import 'package:mitra_partner_app/core/widgets/brand_loading_indicator.dart';
import 'package:mitra_partner_app/data/models/chat_models.dart';
import 'package:mitra_partner_app/data/models/id_document_type.dart';
import 'package:mitra_partner_app/features/create_profile/bloc/create_profile_bloc.dart';
import 'package:mitra_partner_app/features/create_profile/view/create_profile_screen.dart';
import 'package:mitra_partner_app/features/profile/bloc/profile_bloc.dart';
import 'package:mitra_partner_app/features/profile/view/profile_screen.dart';

import 'helpers/fake_api.dart';

const _photo422Message =
    'This image is not allowed because it looks like explicit (18+) content';
const _video422Message =
    'This video is not allowed because it looks like explicit (18+) content';

File _tempMediaFile(String name, {int bytes = 128}) {
  final dir = Directory.systemTemp.createTempSync('mitra_moderation');
  addTearDown(() => dir.deleteSync(recursive: true));
  return File('${dir.path}/$name')..writeAsBytesSync(List.filled(bytes, 5));
}

Widget _harness(
  AppDependencies deps,
  Widget child, {
  NavigatorObserver? observer,
}) => MultiRepositoryProvider(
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
    navigatorObservers: [?observer],
    home: child,
  ),
);

void main() {
  group('upload timeouts & verification exclusion', () {
    test('photo endpoints use >= 120s timeout and video endpoints >= 5m', () async {
      final api = FakeApi();
      api.routes['POST /partners/chats/c1/messages/image'] = (_) =>
          const FakeReply({
            'conversationId': 'c1',
            'message': {
              '_id': 'img1',
              'conversationId': 'c1',
              'senderRole': 'partner',
              'type': 'image',
              'imageUrl': 'https://host/chat.jpg',
            },
          }, status: 201);
      api.routes['POST /partners/me/reels'] = (_) =>
          const FakeReply({'ok': true}, status: 201);
      api.routes['POST /partners/me/videos'] = (_) =>
          const FakeReply({'ok': true});
      final deps = await fakeDependencies(api);
      final photo = _tempMediaFile('photo.jpg');
      final video = _tempMediaFile('clip.mp4');

      await deps.chats.sendImage('c1', photo.path);
      await deps.partners.updateProfile(
        name: 'Riya',
        languages: ['Hindi'],
        bio: 'Hi',
        age: 24,
        avatarPath: photo.path,
      );
      await deps.partners.uploadGalleryPhotos([photo.path]);
      await deps.partners.uploadPreviewVideo(video.path);
      await deps.partners.uploadReel(video.path);
      await deps.partners.uploadProfileVideos([
        video.path,
        video.path,
        video.path,
      ]);
      await deps.partners.submitVerification(
        idType: IdDocumentType.aadhaar,
        idImagePath: photo.path,
        selfieImagePath: photo.path,
      );

      RequestOptions reqFor(String method, String path) => api.requests
          .firstWhere((r) => r.method == method && r.path == path);

      for (final (method, path) in [
        ('POST', '/partners/chats/c1/messages/image'),
        ('PATCH', '/partners/me'),
        ('POST', '/partners/me/assets'),
      ]) {
        final req = reqFor(method, path);
        expect(
          req.sendTimeout!.inSeconds,
          greaterThanOrEqualTo(120),
          reason: '$method $path sendTimeout',
        );
        expect(
          req.receiveTimeout!.inSeconds,
          greaterThanOrEqualTo(120),
          reason: '$method $path receiveTimeout',
        );
      }

      for (final path in [
        '/partners/me/preview-video',
        '/partners/me/reels',
        '/partners/me/videos',
      ]) {
        final req = reqFor('POST', path);
        expect(
          req.sendTimeout!.inMinutes,
          greaterThanOrEqualTo(5),
          reason: 'POST $path sendTimeout',
        );
        expect(
          req.receiveTimeout!.inMinutes,
          greaterThanOrEqualTo(5),
          reason: 'POST $path receiveTimeout',
        );
      }

      // Verification endpoint timeouts must remain unchanged (ApiConfig defaults).
      final verifyReq = reqFor('POST', '/partners/verification');
      expect(verifyReq.sendTimeout, ApiConfig.sendTimeout);
      expect(verifyReq.receiveTimeout, ApiConfig.receiveTimeout);
    });
  });

  group('422 content rejection handling', () {
    test('ApiException marks 422 as content rejected with non-generic fallback', () {
      final withServerMsg = ApiException.fromResponse(
        Response(
          requestOptions: RequestOptions(path: '/partners/me/reels'),
          statusCode: 422,
          data: const {'message': _video422Message},
        ),
      );
      expect(withServerMsg.isContentRejected, isTrue);
      expect(withServerMsg.statusCode, 422);
      expect(withServerMsg.message, _video422Message);

      final emptyBody422 = ApiException.fromResponse(
        Response(
          requestOptions: RequestOptions(path: '/partners/me/reels'),
          statusCode: 422,
          data: const <String, dynamic>{},
        ),
      );
      expect(emptyBody422.isContentRejected, isTrue);
      expect(emptyBody422.message, AppStrings.videoNotAllowed.contains('another')
          ? ApiException.contentRejectedFallbackMessage
          : ApiException.contentRejectedFallbackMessage);
      expect(
        emptyBody422.message.toLowerCase(),
        isNot(contains('something went wrong')),
      );
    });

    test('rejected single uploads throw clear 422 message and never retry', () async {
      final api = FakeApi();
      api.routes['POST /partners/chats/c1/messages/image'] = (_) =>
          const FakeReply({'message': _photo422Message}, status: 422);
      api.routes['PATCH /partners/me'] = (_) =>
          const FakeReply({'message': _photo422Message}, status: 422);
      api.routes['POST /partners/me/preview-video'] = (_) =>
          const FakeReply({'message': _video422Message}, status: 422);
      api.routes['POST /partners/me/reels'] = (_) =>
          const FakeReply({'message': _video422Message}, status: 422);
      api.routes['POST /partners/me/assets'] = (_) =>
          const FakeReply({'message': _photo422Message}, status: 422);
      api.routes['POST /partners/me/videos'] = (_) =>
          const FakeReply({'message': _video422Message}, status: 422);
      final deps = await fakeDependencies(api);
      final photo = _tempMediaFile('explicit.jpg');
      final video = _tempMediaFile('explicit.mp4');

      await expectLater(
        deps.chats.sendImage('c1', photo.path),
        throwsA(
          isA<ApiException>()
              .having((e) => e.isContentRejected, 'isContentRejected', isTrue)
              .having((e) => e.message, 'message', _photo422Message),
        ),
      );
      expect(
        api.requests.where(
          (r) => r.path == '/partners/chats/c1/messages/image',
        ),
        hasLength(1),
      );

      await expectLater(
        deps.partners.updateProfile(
          name: 'Riya',
          languages: ['Hindi'],
          bio: 'Bio',
          age: 24,
          avatarPath: photo.path,
        ),
        throwsA(
          isA<ApiException>().having((e) => e.message, 'message', _photo422Message),
        ),
      );
      expect(
        api.requests.where((r) => r.method == 'PATCH' && r.path == '/partners/me'),
        hasLength(1),
      );

      await expectLater(
        deps.partners.uploadPreviewVideo(video.path),
        throwsA(
          isA<ApiException>().having((e) => e.message, 'message', _video422Message),
        ),
      );
      expect(
        api.requests.where((r) => r.path == '/partners/me/preview-video'),
        hasLength(1),
      );

      await expectLater(
        deps.partners.uploadReel(video.path),
        throwsA(
          isA<ApiException>().having((e) => e.message, 'message', _video422Message),
        ),
      );
      expect(
        api.requests.where((r) => r.path == '/partners/me/reels'),
        hasLength(1),
      );

      await expectLater(
        deps.partners.uploadGalleryPhotos([photo.path]),
        throwsA(
          isA<ApiException>().having((e) => e.message, 'message', _photo422Message),
        ),
      );
      expect(
        api.requests.where((r) => r.path == '/partners/me/assets'),
        hasLength(1),
      );

      // Multi-video (/me/videos) fails the whole request and tells the partner
      // to remove the bad file and upload again.
      await expectLater(
        deps.partners.uploadProfileVideos([video.path, video.path, video.path]),
        throwsA(
          isA<ApiException>()
              .having((e) => e.isContentRejected, 'isContentRejected', isTrue)
              .having(
                (e) => e.message,
                'message',
                allOf(contains(_video422Message), contains('remove')),
              ),
        ),
      );
      expect(
        api.requests.where((r) => r.path == '/partners/me/videos'),
        hasLength(1),
      );
    });

    test('HTTP 429 is mapped to rateLimited with Retry-After and not 422', () {
      final ex = ApiException.fromResponse(
        Response<dynamic>(
          requestOptions: RequestOptions(path: '/partners/me/videos'),
          statusCode: 429,
          headers: Headers.fromMap({
            'retry-after': ['45'],
          }),
          data: {
            'message':
                'The server is busy checking other uploads. Please try again in a minute.',
          },
        ),
      );
      expect(ex.isRateLimited, isTrue);
      expect(ex.isContentRejected, isFalse);
      expect(ex.type, ApiErrorType.rateLimited);
      expect(ex.statusCode, 429);
      expect(ex.retryAfterSeconds, 45);
      expect(ex.message, ApiException.serverBusyMessage);
    });

    test('uploadProfileVideo surfaces 429 busy error without retry', () async {
      final api = FakeApi();
      api.routes['POST /partners/me/videos'] = (_) => const FakeReply(
        {
          'message':
              'The server is busy checking other uploads. Please try again in a minute.',
        },
        status: 429,
      );
      final deps = await fakeDependencies(api);
      final video = _tempMediaFile('busy.mp4');

      await expectLater(
        deps.partners.uploadProfileVideo(video.path),
        throwsA(
          isA<ApiException>()
              .having((e) => e.isRateLimited, 'isRateLimited', isTrue)
              .having((e) => e.isContentRejected, 'isContentRejected', isFalse)
              .having((e) => e.message, 'message', ApiException.serverBusyMessage),
        ),
      );
      expect(
        api.requests.where(
          (r) => r.method == 'POST' && r.path == '/partners/me/videos',
        ),
        hasLength(1),
      );
    });
  });

  group('Edit profile avatar rejection keeps old avatar on screen', () {
    test(
      'CreateProfileBloc clears rejected avatarPath on 422 while preserving saved profile',
      () async {
        final api = FakeApi()
          ..partner['avatarUrl'] = 'https://host/old-avatar.jpg'
          ..routes['PATCH /partners/me'] = (_) =>
              const FakeReply({'message': _photo422Message}, status: 422);
        final deps = await fakeDependencies(api);
        final bloc = CreateProfileBloc(
          repository: deps.partners,
          isEditing: true,
        );
        bloc.add(const CreateProfileStarted());
        await bloc.stream.firstWhere(
          (s) => s.status != CreateProfileStatus.loading,
        );
        expect(bloc.state.profile!.avatarUrl, 'https://host/old-avatar.jpg');

        final badAvatar = _tempMediaFile('bad-avatar.jpg');
        bloc.add(CreateProfileAvatarPicked(badAvatar.path));
        await Future<void>.delayed(Duration.zero);
        expect(bloc.state.avatarPath, badAvatar.path);

        bloc.add(const CreateProfileSubmitted());
        await bloc.stream.firstWhere(
          (s) => s.status == CreateProfileStatus.failure,
        );

        expect(bloc.state.error, _photo422Message);
        expect(bloc.state.avatarPath, isNull);
        expect(bloc.state.profile!.avatarUrl, 'https://host/old-avatar.jpg');
        await bloc.close();
      },
    );

    testWidgets(
      'CreateProfileScreen shows only upload button loader and locks screen while saving avatar',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final api = FakeApi()..responseDelay = const Duration(milliseconds: 250);
        api.routes['PATCH /partners/me'] = (_) =>
            const FakeReply({'message': _photo422Message}, status: 422);
        api.routes['GET /partners/me/videos'] = (_) =>
            const FakeReply({'videos': <String>[]});
        final badAvatar = _tempMediaFile('bad-avatar.jpg');
        final deps = await fakeDependencies(api, imagePath: badAvatar.path);

        await tester.pumpWidget(
          _harness(deps, const CreateProfileScreen(isEditing: true)),
        );
        await tester.pumpAndSettle();

        // Pick the photo using the camera badge.
        await tester.tap(find.text('📷'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(AppStrings.save));
        await tester.pumpAndSettle();

        await tester.runAsync(() async {
          await tester.tap(find.text(AppStrings.save));
          await tester.pump(const Duration(milliseconds: 50));

          // Only the button's loader appears (no duplicate second loader or checking text).
          expect(find.byType(BrandLoadingIndicator), findsNothing);
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(find.textContaining('Checking'), findsNothing);
          final popScope = tester.widget<PopScope>(find.byType(PopScope));
          expect(popScope.canPop, isFalse);

          for (var i = 0; i < 15; i++) {
            await tester.pump(const Duration(milliseconds: 40));
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        await tester.pumpAndSettle();

        expect(find.text(_photo422Message), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        final popScopeAfter = tester.widget<PopScope>(find.byType(PopScope));
        expect(popScopeAfter.canPop, isTrue);
      },
    );
  });

  group('ProfileScreen reel & post upload check UX', () {
    test(
      'ProfileBloc keeps old reels on 422 video rejection and does not retry',
      () async {
        final api = FakeApi()
          ..partner['reels'] = [
            {
              '_id': 'r-old',
              'type': 'reel',
              'url': 'https://host/old-reel.mp4',
            },
          ]
          ..routes['POST /partners/me/reels'] = (_) =>
              const FakeReply({'message': _video422Message}, status: 422);
        final deps = await fakeDependencies(api);
        final bloc = ProfileBloc(
          repository: deps.partners,
          authRepository: deps.auth,
        );
        bloc.add(const ProfileStarted());
        await bloc.stream.firstWhere((s) => s.hasData);

        final badReel = _tempMediaFile('bad-reel.mp4');
        bloc.add(
          ProfileMediaUploadRequested(paths: [badReel.path], isReel: true),
        );
        await bloc.stream.firstWhere((s) => !s.isUploading && s.uploadError != null);

        expect(bloc.state.uploadError, _video422Message);
        expect(bloc.state.profile!.reels.map((r) => r.url), [
          'https://host/old-reel.mp4',
        ]);
        expect(
          api.requests.where((r) => r.path == '/partners/me/reels'),
          hasLength(1),
        );
        await bloc.close();
      },
    );

    testWidgets(
      'ProfileScreen shows only themed animated loader during reel upload and shows 422 error',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final api = FakeApi()
          ..responseDelay = const Duration(milliseconds: 250)
          ..routes['POST /partners/me/reels'] = (_) =>
              const FakeReply({'message': _video422Message}, status: 422);
        final badReel = _tempMediaFile('reel.mp4');
        final deps = await fakeDependencies(api, imagePath: badReel.path);
        final bloc = ProfileBloc(
          repository: deps.partners,
          authRepository: deps.auth,
        )..add(const ProfileStarted());
        addTearDown(bloc.close);

        await tester.pumpWidget(
          _harness(
            deps,
            BlocProvider.value(
              value: bloc,
              child: Scaffold(
                body: ProfileScreen(onOpenAvailability: () {}),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('add-reel')));
          await tester.pump(const Duration(milliseconds: 50));

          expect(find.byType(BrandLoadingIndicator), findsOneWidget);
          expect(find.textContaining('Checking'), findsNothing);
          expect(bloc.state.isUploading, isTrue);

          for (var i = 0; i < 15; i++) {
            await tester.pump(const Duration(milliseconds: 40));
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        await tester.pumpAndSettle();

        expect(find.text(_video422Message), findsOneWidget);
        expect(find.byType(BrandLoadingIndicator), findsNothing);
        expect(bloc.state.isUploading, isFalse);
      },
    );
  });

  group('ChatDetailsScreen image upload check UX', () {
    testWidgets(
      'shows only the upload button loader, blocks back navigation while running, and shows 422 cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final api = FakeApi()
          ..responseDelay = const Duration(milliseconds: 250)
          ..routes['POST /partners/chats/c1/messages/image'] = (_) =>
              const FakeReply({'message': _photo422Message}, status: 422);
        final badPhoto = _tempMediaFile('explicit-chat.jpg');
        final deps = await fakeDependencies(api, imagePath: badPhoto.path);

        await tester.pumpWidget(
          _harness(
            deps,
            const SizedBox.shrink(),
          ),
        );
        // Push ChatDetailsScreen onto Navigator so PopScope is meaningful.
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        unawaited(
          navigator.pushNamed(
            AppRoutes.chatDetails,
            arguments: const ChatPreview(
              id: 'c1',
              name: 'Rahul',
              lastMessage: 'Hi',
              time: '',
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('attach-image')));
        await tester.pumpAndSettle();

        await tester.runAsync(() async {
          await tester.tap(find.text('Choose from gallery'));
          await tester.pump(const Duration(milliseconds: 50));

          // Only the + attach button's loader appears (no duplicate banner loader).
          expect(find.byType(BrandLoadingIndicator), findsNothing);
          expect(
            find.descendant(
              of: find.byKey(const Key('attach-image')),
              matching: find.byType(CircularProgressIndicator),
            ),
            findsOneWidget,
          );
          expect(find.textContaining('Checking'), findsNothing);
          final popScope = tester.widget<PopScope>(find.byType(PopScope).last);
          expect(popScope.canPop, isFalse);

          for (var i = 0; i < 15; i++) {
            await tester.pump(const Duration(milliseconds: 40));
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        await tester.pumpAndSettle();

        expect(find.text(_photo422Message), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        final popScopeAfter = tester.widget<PopScope>(find.byType(PopScope).last);
        expect(popScopeAfter.canPop, isTrue);

        // No retry happened.
        expect(
          api.requests.where(
            (r) => r.path == '/partners/chats/c1/messages/image',
          ),
          hasLength(1),
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(hours: 2));
      },
    );
  });
}
