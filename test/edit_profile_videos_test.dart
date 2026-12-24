import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/network/api_exception.dart';
import 'package:mitra_partner_app/core/theme/app_theme.dart';
import 'package:mitra_partner_app/data/models/partner_profile.dart';
import 'package:mitra_partner_app/features/create_profile/view/create_profile_screen.dart';

import 'helpers/fake_api.dart';

Widget _harness(AppDependencies deps, {bool isEditing = true}) =>
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: deps.partners),
        RepositoryProvider.value(value: deps.mediaPicker),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: CreateProfileScreen(isEditing: isEditing),
      ),
    );

File _tempVideo() {
  final dir = Directory.systemTemp.createTempSync('mitra_vid_test');
  return File('${dir.path}/clip.mp4')..writeAsBytesSync(List.filled(64, 7));
}

void main() {
  group('Edit Profile video management', () {
    testWidgets('loads GET /partners/me/videos and shows preview video card', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = FakeApi();
      api.partner = {
        '_id': 'p1',
        'name': 'Riya',
        'age': 24,
        'languages': ['Hindi'],
        'previewVideoUrl': 'https://cdn.example.com/preview.mp4',
        'previewVideoStatus': 'READY',
      };
      api.routes['GET /partners/me/videos'] = (_) => const FakeReply({
        'videos': [
          'https://cdn.example.com/v0.mp4',
          {'url': 'https://cdn.example.com/v1.mp4'},
        ],
      });

      final deps = await fakeDependencies(api);
      await tester.pumpWidget(_harness(deps));
      await tester.pumpAndSettle();

      expect(
        api.requests.where(
          (r) => r.method == 'GET' && r.path == '/partners/me/videos',
        ),
        hasLength(1),
      );
      expect(find.byKey(const Key('edit-preview-video-card')), findsOneWidget);
      expect(find.text(AppStrings.previewVideoReady), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-video-tile-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-video-tile-1')), findsOneWidget);
      expect(find.text('#1'), findsOneWidget);
      expect(find.text('#2'), findsOneWidget);
    });

    testWidgets(
      'uploads single profile video with field video and deletes 0-based index',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final videos = <String>[
          'https://cdn.example.com/v0.mp4',
          'https://cdn.example.com/v1.mp4',
        ];
        final videoFile = _tempVideo();
        final api = FakeApi();
        api.partner = {
          '_id': 'p1',
          'name': 'Riya',
          'age': 24,
          'languages': ['Hindi'],
        };
        api.routes['GET /partners/me/videos'] = (_) =>
            FakeReply({'videos': List<String>.from(videos)});
        api.routes['POST /partners/me/videos'] = (_) {
          videos.add('https://cdn.example.com/v2.mp4');
          return FakeReply({'videos': List<String>.from(videos)});
        };
        api.routes['DELETE /partners/me/videos/1'] = (_) {
          videos.removeAt(1);
          return FakeReply({'videos': List<String>.from(videos)});
        };

        final deps = await fakeDependencies(api, imagePath: videoFile.path);
        await tester.pumpWidget(_harness(deps));
        await tester.pumpAndSettle();

        // Add video (POST /partners/me/videos, multipart field `video`).
        final addBtn = find.byKey(const Key('edit-profile-video-add'));
        await tester.ensureVisible(addBtn);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(addBtn);
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 25));
            await Future<void>.delayed(const Duration(milliseconds: 15));
          }
        });
        await tester.pumpAndSettle();

        final uploadReq = api.requests.lastWhere(
          (r) => r.method == 'POST' && r.path == '/partners/me/videos',
        );
        final form = uploadReq.data as FormData;
        expect(form.files.map((e) => e.key), ['video']);
        expect(
          find.byKey(const ValueKey('profile-video-tile-2')),
          findsOneWidget,
        );

        // Delete index 1 (0-based -> DELETE /partners/me/videos/1).
        final delBtn = find.byKey(const ValueKey('delete-profile-video-1'));
        await tester.ensureVisible(delBtn);
        await tester.tap(delBtn);
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.deleteVideoTitle), findsOneWidget);
        expect(find.text(AppStrings.deleteVideoMessage(2)), findsOneWidget);
        await tester.tap(find.byKey(const Key('confirm-delete-video')));
        await tester.pumpAndSettle();

        expect(
          api.requests.where(
            (r) => r.method == 'DELETE' && r.path == '/partners/me/videos/1',
          ),
          hasLength(1),
        );
        expect(
          find.byKey(const ValueKey('profile-video-tile-2')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('profile-video-tile-1')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'uploads and deletes single preview video via preview-video endpoints',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final videoFile = _tempVideo();
        String? currentPreviewUrl;
        String? currentPreviewStatus;
        final api = FakeApi();
        api.routes['GET /partners/me'] = (_) => FakeReply({
          'partner': {
            '_id': 'p1',
            'name': 'Riya',
            'age': 24,
            'languages': ['Hindi'],
            'previewVideoUrl': ?currentPreviewUrl,
            'previewVideoStatus': ?currentPreviewStatus,
          },
        });
        api.routes['GET /partners/me/videos'] = (_) =>
            const FakeReply({'videos': <String>[]});
        api.routes['POST /partners/me/preview-video'] = (_) {
          currentPreviewUrl = 'https://cdn.example.com/preview.mp4';
          currentPreviewStatus = 'PROCESSING';
          return const FakeReply({'previewVideoStatus': 'PROCESSING'});
        };
        api.routes['DELETE /partners/me/preview-video'] = (_) {
          currentPreviewUrl = null;
          currentPreviewStatus = null;
          return const FakeReply({'ok': true});
        };

        final deps = await fakeDependencies(api, imagePath: videoFile.path);
        await tester.pumpWidget(_harness(deps));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('edit-preview-video-add')), findsOneWidget);
        expect(find.text('0/1'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const Key('edit-preview-video-add')),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('edit-preview-video-add')));
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 25));
            await Future<void>.delayed(const Duration(milliseconds: 15));
          }
        });
        await tester.pumpAndSettle();

        final uploadReq = api.requests.lastWhere(
          (r) => r.method == 'POST' && r.path == '/partners/me/preview-video',
        );
        final form = uploadReq.data as FormData;
        expect(form.files.map((e) => e.key), ['previewVideo']);
        expect(find.byKey(const Key('edit-preview-video-card')), findsOneWidget);
        expect(find.text('1/1'), findsOneWidget);

        await tester.tap(find.byKey(const Key('edit-preview-video-delete')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm-delete-video')));
        await tester.pumpAndSettle();

        expect(
          api.requests.where(
            (r) =>
                r.method == 'DELETE' && r.path == '/partners/me/preview-video',
          ),
          hasLength(1),
        );
        expect(find.byKey(const Key('edit-preview-video-add')), findsOneWidget);
        expect(find.text('0/1'), findsOneWidget);
      },
    );

    testWidgets('registration mode does not fetch or show edit video sections', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = FakeApi();
      final deps = await fakeDependencies(api);
      await tester.pumpWidget(_harness(deps, isEditing: false));
      await tester.pumpAndSettle();

      expect(
        api.requests.where(
          (r) => r.method == 'GET' && r.path == '/partners/me/videos',
        ),
        isEmpty,
      );
      expect(find.byKey(const Key('edit-preview-video-add')), findsNothing);
      expect(find.byKey(const Key('edit-profile-video-add')), findsNothing);
    });

    test(
      'GET /partners/me/videos parses previewVideo, videos, and reels together',
      () async {
        final api = FakeApi();
        api.routes['GET /partners/me/videos'] = (_) => const FakeReply({
          'previewVideo': 'https://cdn.example.com/preview.mp4',
          'previewVideoStatus': 'READY',
          'videos': ['https://cdn.example.com/v0.mp4'],
          'reels': ['https://cdn.example.com/r0.mp4'],
        });
        final deps = await fakeDependencies(api);
        final info = await deps.partners.fetchPartnerVideos();

        expect(info.previewVideo?.url, 'https://cdn.example.com/preview.mp4');
        expect(info.previewVideoStatus, 'READY');
        expect(info.videos.map((v) => v.url), ['https://cdn.example.com/v0.mp4']);
        expect(info.reels.map((r) => r.url), ['https://cdn.example.com/r0.mp4']);
      },
    );

    test(
      'uploadProfileVideos sends one POST per video with field name video',
      () async {
        final videoFile = _tempVideo();
        final api = FakeApi();
        api.routes['POST /partners/me/videos'] = (_) =>
            const FakeReply({'ok': true});
        final deps = await fakeDependencies(api);

        await deps.partners.uploadProfileVideos([videoFile.path, videoFile.path]);

        final posts = api.requests
            .where((r) => r.method == 'POST' && r.path == '/partners/me/videos')
            .toList();
        expect(posts, hasLength(2));
        for (final req in posts) {
          expect((req.data as FormData).files.map((e) => e.key), ['video']);
        }
      },
    );

    test(
      'GET /partners/upload-limits enforces max file size before uploading',
      () async {
        final dir = Directory.systemTemp.createTempSync('mitra_limit_test');
        final bigFile = File('${dir.path}/big.jpg')
          ..writeAsBytesSync(List.filled(2 * 1024 * 1024, 1)); // 2 MB
        final api = FakeApi();
        api.routes['GET /partners/upload-limits'] = (_) => const FakeReply({
          'profilePhotoMb': 10,
          'galleryImageMb': 1,
          'previewVideoMb': 100,
          'profileVideoMb': 100,
          'reelMb': 50,
        });
        final deps = await fakeDependencies(api);

        final limits = await deps.partners.fetchUploadLimits(forceRefresh: true);
        expect(
          limits,
          const PartnerUploadLimits(
            profilePhotoMb: 10,
            galleryImageMb: 1,
            previewVideoMb: 100,
            profileVideoMb: 100,
            reelMb: 50,
          ),
        );

        await expectLater(
          deps.partners.uploadGalleryPhotos([bigFile.path]),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              AppStrings.fileTooLarge('Gallery image', 1),
            ),
          ),
        );
        expect(
          api.requests.where(
            (r) => r.method == 'POST' && r.path == '/partners/me/assets',
          ),
          isEmpty,
        );
      },
    );
  });
}
