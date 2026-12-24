import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
// The interface video_player itself is built on; only tests fake it.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// A video player with no video: tests decide when it moves and finishes.
class FakeVideoPlatform extends VideoPlayerPlatform {
  /// The player cannot open the URL.
  bool failToOpen = false;

  /// URLs opened, in order.
  final List<String> opened = [];

  /// What `getPosition` answers: zero until the test "plays" some of it.
  Duration position = Duration.zero;

  final _events = <int, StreamController<VideoEvent>>{};
  var _next = 0;

  /// Makes this the app's video platform.
  static FakeVideoPlatform install() =>
      VideoPlayerPlatform.instance = FakeVideoPlatform();

  /// How often play was asked for.
  int plays = 0;

  /// Something outside the app stops the video (a sound, a phone event).
  void stopFromOutside() => _events[_next - 1]!.add(
    VideoEvent(
      eventType: VideoEventType.isPlayingStateUpdate,
      isPlaying: false,
    ),
  );

  void complete() => _events[_next - 1]!.add(
    VideoEvent(eventType: VideoEventType.completed),
  );

  @override
  Future<void> init() async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    opened.add(options.dataSource.uri!);
    final id = _next++;
    final events = _events[id] = StreamController<VideoEvent>();
    if (failToOpen) {
      events.addError(PlatformException(code: 'cannot-open', message: 'cannot open'));
    } else {
      events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 20),
          size: const Size(720, 1280),
        ),
      );
    }
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {}

  @override
  Future<void> play(int playerId) async => plays++;

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<Duration> getPosition(int playerId) async => position;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}
