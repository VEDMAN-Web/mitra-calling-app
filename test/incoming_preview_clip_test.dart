import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/widgets/ring_stage.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/features/recorded_call/view/incoming_recorded_call_screen.dart';
import 'package:video_player/video_player.dart';

import 'support/fake_video_platform.dart';

/// The ringing screen plays the partner's uploaded clip; without one (or when
/// it cannot play) it shows the profile picture instead.
void main() {
  const clip = 'https://example.com/clip.mp4';
  const partner = ProfileModel(id: 'p1', name: 'Meera');
  final accept = find.byKey(const ValueKey('recorded-call-accept'));
  final decline = find.byKey(const ValueKey('recorded-call-decline'));

  Future<FakeVideoPlatform> ring(
    WidgetTester tester, {
    String? url,
    bool fail = false,
    VoidCallback? onAccept,
  }) async {
    final videos = FakeVideoPlatform.install()..failToOpen = fail;
    await tester.pumpWidget(
      MaterialApp(
        home: IncomingRecordedCallScreen(
          profile: partner,
          previewVideoUrl: url,
          onAccept: onAccept ?? () {},
          onDecline: () {},
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    return videos;
  }

  testWidgets('no uploaded clip: the profile picture, no video', (
    tester,
  ) async {
    final videos = await ring(tester);
    expect(videos.opened, isEmpty);
    expect(find.byType(VideoPlayer), findsNothing);
    expect(find.byType(RingAvatar), findsOneWidget);
    expect(accept, findsOneWidget);
    expect(decline, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('uploaded clip: it plays instead of the picture', (tester) async {
    final videos = await ring(tester, url: clip);
    expect(videos.opened, [clip]);
    expect(find.byType(VideoPlayer), findsOneWidget);
    expect(find.byType(RingAvatar), findsNothing);
    expect(accept, findsOneWidget);
    expect(decline, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a clip that cannot play: the profile picture', (tester) async {
    final videos = await ring(tester, url: clip, fail: true);
    expect(videos.opened, [clip]);
    expect(find.byType(VideoPlayer), findsNothing);
    expect(find.byType(RingAvatar), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Accept works while the clip plays', (tester) async {
    var accepted = 0;
    await ring(tester, url: clip, onAccept: () => accepted++);
    await tester.tap(accept);
    await tester.tap(accept);
    expect(accepted, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
