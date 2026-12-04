import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/config/startup_popups.dart';
import 'package:mitra_user_app/core/media/drive_url.dart';
import 'package:mitra_user_app/core/network/api_config.dart';
import 'package:mitra_user_app/data/models/discover_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/features/discover/view/discover_card_media.dart';

const _drive =
    'https://drive.google.com/file/d/1xKg2CuEPz9maz8fV4X0D7WqoXf2LUSOV/view?usp=drivesdk';

Map<String, dynamic> _json({Object? preview = _drive}) => {
  'id': '6b051720a391c23dc96bfa26',
  'name': 'Zoya',
  'age': 27,
  'bio': "Hi, I'm Zoya! Let's chat",
  'avatarUrl': '/uploads/partners/dummy-girl-17.jpg',
  'assets': ['https://x.test/a.jpg', 3, null],
  'selfieImageUrl': 'https://example.com/selfie.jpg',
  'previewUrl': preview,
  'languages': ['English', 'Hindi'],
  'isOnline': true,
  'isVip': false,
  'isFavorited': false,
};

void main() {
  group('Discover response & model', () {
    test('parses the documented response, including hasMore', () {
      final r = DiscoverResponse.fromJson({
        'limit': 10,
        'hasMore': true,
        'profiles': [_json()],
      });
      expect(r.hasMore, isTrue);
      expect(r.limit, 10);
      final p = r.profiles.single;
      expect(p.name, 'Zoya');
      expect(p.previewUrl, _drive);
      expect(p.isVip, isFalse);
      expect(p.assets, ['https://x.test/a.jpg']);
      expect(p.selfieUrl, 'https://example.com/selfie.jpg');
    });

    test('hasMore false from the server is respected', () {
      final r = DiscoverResponse.fromJson({
        'limit': 10,
        'hasMore': false,
        'profiles': [for (var i = 0; i < 10; i++) _json()],
      });
      expect(r.hasMore, isFalse);
    });

    test('null / missing fields are safe', () {
      final p = ProfileModel.fromJson({
        'id': 'x',
        'name': null,
        'selfieImageUrl': null,
        'previewUrl': null,
        'assets': null,
        'isVip': null,
      });
      expect(p.name, '');
      expect(p.videoUrl, isNull);
      expect(p.selfieUrl, isNull);
      expect(p.assets, isEmpty);
      expect(p.isVip, isFalse);
    });

    test('selfie first; avatar (made absolute) only as a fallback', () {
      final p = ProfileModel.fromJson({..._json(), 'selfieImageUrl': ''});
      expect(
        p.selfieUrl,
        ApiConfig.resolveUrl('/uploads/partners/dummy-girl-17.jpg'),
      );
    });
  });

  group('Drive links', () {
    test('share link becomes a direct, streamable URL', () {
      expect(
        playableVideoUrl(_drive),
        'https://drive.usercontent.google.com/download?id=1xKg2CuEPz9maz8fV4X0D7WqoXf2LUSOV&export=download&confirm=t',
      );
      expect(
        playableVideoUrl('https://drive.google.com/open?id=abc'),
        driveDirectUrl('abc'),
      );
    });

    test('other http links stay; junk is ignored', () {
      expect(
        playableVideoUrl('https://cdn.test/v.mp4'),
        'https://cdn.test/v.mp4',
      );
      expect(playableVideoUrl(''), isNull);
      expect(playableVideoUrl('not a url'), isNull);
    });
  });

  group('Card media rule', () {
    Future<void> pumpCard(WidgetTester tester, int index) async {
      final profile = ProfileModel.fromJson(_json());
      await tester.pumpWidget(
        RepositoryProvider.value(
          value: const StartupPopups(),
          child: MaterialApp(
            home: SizedBox(
              width: 180,
              height: 260,
              child: DiscoverCardMedia(profile: profile, index: index),
            ),
          ),
        ),
      );
    }

    for (final index in [0, 7]) {
      testWidgets('index $index plays the preview video', (tester) async {
        await pumpCard(tester, index);
        expect(
          find.byKey(const ValueKey('card-video-6b051720a391c23dc96bfa26')),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());
      });
    }

    for (final index in [8, 15]) {
      testWidgets('index $index shows the avatar photo only', (tester) async {
        await pumpCard(tester, index);
        expect(
          find.byKey(const ValueKey('card-video-6b051720a391c23dc96bfa26')),
          findsNothing,
        );
        final image = tester.widget<Image>(find.byType(Image));
        expect(
          (image.image as ResizeImage).imageProvider,
          isA<NetworkImage>().having(
            (n) => n.url,
            'url',
            ApiConfig.resolveUrl('/uploads/partners/dummy-girl-17.jpg'),
          ),
        );
      });
    }
  });

  group('Video cache', () {
    testWidgets('same position + URL reuses the player (no reload)', (
      tester,
    ) async {
      final cache = DiscoverVideoCache();
      addTearDown(cache.dispose);
      final a = cache.entryFor(0, 'https://v.test/0.mp4');
      expect(cache.entryFor(0, 'https://v.test/0.mp4'), same(a));
      expect(cache.entryFor(1, 'https://v.test/1.mp4'), isNot(same(a)));
    });

    testWidgets('a different video at a position replaces the old one', (
      tester,
    ) async {
      final cache = DiscoverVideoCache();
      addTearDown(cache.dispose);
      final a = cache.entryFor(0, 'https://v.test/0.mp4');
      final b = cache.entryFor(0, 'https://v.test/other.mp4');
      expect(b, isNot(same(a)));
      await tester.pump(); // old one is disposed after the frame
      expect(a.isDisposed, isTrue);
      expect(b.isDisposed, isFalse);
    });

    testWidgets('clear (pull-to-refresh) drops every player', (tester) async {
      final cache = DiscoverVideoCache();
      addTearDown(cache.dispose);
      var notified = 0;
      cache.addListener(() => notified++);
      final a = cache.entryFor(0, 'https://v.test/0.mp4');
      cache.clear();
      expect(notified, 1);
      await tester.pump();
      expect(a.isDisposed, isTrue);
      expect(cache.entryFor(0, 'https://v.test/0.mp4'), isNot(same(a)));
    });
  });
}
