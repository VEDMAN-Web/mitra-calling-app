import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/config/splash_duration.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/core/theme/app_theme.dart';
import 'package:mitra_partner_app/features/create_profile/bloc/create_profile_bloc.dart';

import 'helpers/fake_api.dart';

File _fileOfSize(int bytes) {
  final dir = Directory.systemTemp.createTempSync('mitra_create_profile');
  addTearDown(() => dir.deleteSync(recursive: true));
  return File('${dir.path}/pick.jpg')..writeAsBytesSync(List.filled(bytes, 3));
}

Future<CreateProfileBloc> _started(FakeApi api) async {
  final deps = await fakeDependencies(api);
  final bloc = CreateProfileBloc(
    repository: deps.partners,
    pollInterval: const Duration(milliseconds: 5),
  );
  bloc.add(const CreateProfileStarted());
  await bloc.stream.firstWhere((s) => s.status != CreateProfileStatus.loading);
  return bloc;
}

/// Fills every mandatory field except what the test wants missing.
void _fillRequired(
  CreateProfileBloc bloc,
  String path, {
  bool age = true,
  bool previewVideo = true,
  bool videos = true,
  bool gallery = true,
}) {
  if (age) bloc.add(const CreateProfileAgeChanged('25'));
  if (previewVideo) bloc.add(CreateProfilePreviewVideoPicked(path));
  if (videos) {
    for (var i = 0; i < 3; i++) {
      bloc.add(CreateProfileVideoPicked(i, path));
    }
  }
  if (gallery) {
    bloc.add(CreateProfileGalleryPicked([path, path, path]));
  }
}

void main() {
  group('age', () {
    test('required, must be a number, and 18 or older', () async {
      final bloc = await _started(FakeApi());

      bloc.add(const CreateProfileAgeChanged(''));
      bloc.add(const CreateProfileSubmitted());
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.ageError, AppStrings.ageRequired);

      bloc.add(const CreateProfileAgeChanged('17'));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.isAgeValid, isFalse);
      expect(bloc.state.ageError, AppStrings.ageMinimum);

      bloc.add(const CreateProfileAgeChanged('18'));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.isAgeValid, isTrue);
      expect(bloc.state.ageError, isNull);
      await bloc.close();
    });
  });

  group('required media', () {
    test('exactly 3 videos: fewer or more never satisfies it', () async {
      final bloc = await _started(FakeApi());
      bloc.add(const CreateProfileVideoPicked(0, 'a'));
      bloc.add(const CreateProfileVideoPicked(1, 'b'));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.videosComplete, isFalse);
      bloc.add(const CreateProfileVideoPicked(2, 'c'));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.videosComplete, isTrue);
      // Replacing a slot keeps it at 3, not 4.
      bloc.add(const CreateProfileVideoPicked(1, 'b2'));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.videosPicked, 3);
      await bloc.close();
    });

    test('gallery accepts 3 to 5 and never more than 5', () async {
      final bloc = await _started(FakeApi());
      bloc.add(const CreateProfileGalleryPicked(['a', 'b']));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.galleryValid, isFalse);
      bloc.add(const CreateProfileGalleryPicked(['c']));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.galleryValid, isTrue);
      bloc.add(const CreateProfileGalleryPicked(['d', 'e', 'f']));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.galleryPaths, hasLength(5));
      expect(bloc.state.galleryValid, isTrue);

      bloc.add(const CreateProfileGalleryPhotoRemoved(0));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.galleryPaths, hasLength(4));
      await bloc.close();
    });

    test(
      'submit without the media filled in just asks for it, no API call',
      () async {
        final api = FakeApi();
        final bloc = await _started(api);
        bloc.add(const CreateProfileNameChanged('Priya'));
        bloc.add(const CreateProfileLanguageToggled('Hindi'));
        bloc.add(const CreateProfileAgeChanged('25'));
        bloc.add(const CreateProfileSubmitted());
        await Future<void>.delayed(Duration.zero);
        expect(bloc.state.status, isNot(CreateProfileStatus.saving));
        expect(bloc.state.showValidation, isTrue);
        expect(api.paths('PATCH'), isEmpty);
        expect(api.paths('POST'), isEmpty);
        await bloc.close();
      },
    );
  });

  group('submit', () {
    test('only counts as created once all 4 calls succeed', () async {
      final api = FakeApi();
      final bloc = await _started(api);
      final path = _fileOfSize(1024).path;
      bloc.add(const CreateProfileNameChanged('Priya'));
      bloc.add(const CreateProfileLanguageToggled('Hindi'));
      _fillRequired(bloc, path);
      bloc.add(const CreateProfileSubmitted());
      await bloc.stream.firstWhere(
        (s) => s.status == CreateProfileStatus.saved,
      );

      expect(api.paths('PATCH'), contains('/partners/me'));
      expect(
        api.paths('POST'),
        containsAll([
          '/partners/me/preview-video',
          '/partners/me/videos',
          '/partners/me/assets',
        ]),
      );
      // Order matches the swagger doc's 3 upload endpoints.
      final order = api.requests
          .where((r) => r.path.startsWith('/partners/me/'))
          .map((r) => r.path)
          .toList();
      expect(order, [
        '/partners/me/preview-video',
        '/partners/me/videos',
        '/partners/me/assets',
      ]);

      final videosCall = api.requests.firstWhere(
        (r) => r.path == '/partners/me/videos',
      );
      final videosForm = videosCall.data as FormData;
      expect(videosForm.files.map((f) => f.key), [
        'videos',
        'videos',
        'videos',
      ]);

      final assetsCall = api.requests.firstWhere(
        (r) => r.path == '/partners/me/assets',
      );
      final assetsForm = assetsCall.data as FormData;
      expect(assetsForm.files, hasLength(3));
      expect(assetsForm.files.every((f) => f.key == 'assets'), isTrue);
      await bloc.close();
    });

    test('a failure partway through stops the rest and is reported', () async {
      final api = FakeApi();
      api.routes['POST /partners/me/videos'] = (_) => const FakeReply({
        'message': 'Exactly 3 videos are required',
      }, status: 400);
      final bloc = await _started(api);
      final path = _fileOfSize(1024).path;
      bloc.add(const CreateProfileNameChanged('Priya'));
      bloc.add(const CreateProfileLanguageToggled('Hindi'));
      _fillRequired(bloc, path);
      bloc.add(const CreateProfileSubmitted());
      await bloc.stream.firstWhere(
        (s) => s.status == CreateProfileStatus.failure,
      );

      expect(bloc.state.error, 'Exactly 3 videos are required');
      // The preview video did upload; the gallery never got the chance to.
      expect(api.paths('POST'), contains('/partners/me/preview-video'));
      expect(api.paths('POST'), isNot(contains('/partners/me/assets')));
      await bloc.close();
    });

    test(
      'a preview video that fails to encode stops the rest and is reported',
      () async {
        final api = FakeApi()..autoResolvePreviewVideo = false;
        final bloc = await _started(api);
        final path = _fileOfSize(1024).path;
        bloc.add(const CreateProfileNameChanged('Priya'));
        bloc.add(const CreateProfileLanguageToggled('Hindi'));
        _fillRequired(bloc, path);
        // Once uploaded, the clip is reported as having failed to encode.
        api.routes['GET /partners/me'] = (_) =>
            FakeReply({'partner': api.partner, 'previewVideoStatus': 'FAILED'});
        bloc.add(const CreateProfileSubmitted());
        await bloc.stream.firstWhere(
          (s) => s.status == CreateProfileStatus.failure,
        );

        expect(bloc.state.error, AppStrings.previewVideoFailed);
        expect(api.paths('POST'), contains('/partners/me/preview-video'));
        expect(api.paths('POST'), isNot(contains('/partners/me/videos')));
        await bloc.close();
      },
    );

    test('a preview video stuck processing eventually times out', () async {
      final api = FakeApi()..autoResolvePreviewVideo = false;
      final deps = await fakeDependencies(api);
      final bloc = CreateProfileBloc(
        repository: deps.partners,
        pollInterval: const Duration(milliseconds: 5),
        pollTimeout: const Duration(milliseconds: 20),
      );
      bloc.add(const CreateProfileStarted());
      await bloc.stream.firstWhere(
        (s) => s.status != CreateProfileStatus.loading,
      );
      final path = _fileOfSize(1024).path;
      bloc.add(const CreateProfileNameChanged('Priya'));
      bloc.add(const CreateProfileLanguageToggled('Hindi'));
      _fillRequired(bloc, path);
      bloc.add(const CreateProfileSubmitted());
      await bloc.stream.firstWhere(
        (s) => s.status == CreateProfileStatus.failure,
      );

      expect(bloc.state.error, AppStrings.previewVideoTimedOut);
      await bloc.close();
    });

    test(
      'editing an existing profile skips the one-time media steps',
      () async {
        final api = FakeApi();
        final deps = await fakeDependencies(api);
        final bloc = CreateProfileBloc(
          repository: deps.partners,
          isEditing: true,
        );
        bloc.add(const CreateProfileStarted());
        await bloc.stream.firstWhere(
          (s) => s.status != CreateProfileStatus.loading,
        );
        bloc.add(const CreateProfileAboutChanged('Updated bio'));
        bloc.add(const CreateProfileSubmitted());
        await bloc.stream.firstWhere(
          (s) => s.status == CreateProfileStatus.saved,
        );
        expect(api.paths('PATCH'), contains('/partners/me'));
        expect(api.paths('POST'), isEmpty);
        await bloc.close();
      },
    );
  });

  group('screen', () {
    Widget harness(AppDependencies deps) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: deps.auth),
        RepositoryProvider.value(value: deps.partners),
        RepositoryProvider.value(value: deps.chats),
        RepositoryProvider.value(value: deps.wallet),
        RepositoryProvider.value(value: deps.mediaPicker),
        RepositoryProvider.value(
          value: const SplashDuration(Duration(hours: 1)),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        onGenerateRoute: AppRouter.onGenerateRoute,
        onGenerateInitialRoutes: (_) => [
          AppRouter.onGenerateRoute(
            const RouteSettings(name: AppRoutes.createProfile),
          ),
        ],
      ),
    );

    Future<void> teardown(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(hours: 2));
    }

    testWidgets('every picker tile goes straight to the gallery, no camera', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final photo = _fileOfSize(2048);
      final deps = await fakeDependencies(FakeApi(), imagePath: photo.path);
      await tester.pumpWidget(harness(deps));
      await tester.pumpAndSettle();

      for (final key in const [
        'preview-video-tile',
        'video-slot-0',
        'gallery-add-tile',
      ]) {
        await tester.ensureVisible(find.byKey(Key(key)));
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        // A camera-or-gallery sheet, if one opened, would show this.
        expect(find.text('Take a photo'), findsNothing);
        expect(find.text('Choose from gallery'), findsNothing);
      }
      expect(find.text(AppStrings.previewVideoSelected), findsOneWidget);
      await teardown(tester);
    });

    testWidgets('Continue says what is missing instead of doing nothing', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // A fresh partner, with no age set yet, unlike the default fixture.
      final api = FakeApi()
        ..partner = {'_id': 'p9', 'name': '', 'languages': <String>[]};
      final deps = await fakeDependencies(api);
      await tester.pumpWidget(harness(deps));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hindi'));
      await tester.ensureVisible(find.text(AppStrings.continueLabel));
      await tester.tap(find.text(AppStrings.continueLabel));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.ageRequired), findsOneWidget);
      expect(find.text(AppStrings.previewVideoRequired), findsOneWidget);
      expect(find.text(AppStrings.profileVideosRequired), findsOneWidget);
      expect(find.text(AppStrings.galleryPhotosRequired), findsOneWidget);
      await teardown(tester);
    });
  });
}
