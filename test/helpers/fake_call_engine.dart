import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:mitra_partner_app/core/services/call_permissions.dart';
import 'package:mitra_partner_app/core/services/sound_service.dart';
import 'package:mitra_partner_app/core/services/video_call_engine.dart';

/// Stands in for Agora: records what the app asks of the engine and lets
/// tests raise engine events.
class FakeVideoCallEngine implements VideoCallEngine {
  final StreamController<VideoEngineEvent> _events = StreamController.broadcast(
    sync: true,
  );

  /// `(token, channel, uid)` per join.
  final List<(String, String, int)> joins = [];
  int leaveCount = 0;
  bool inChannel = false;
  bool? micMuted;
  bool? cameraMuted;
  bool? speakerOn;
  int cameraSwitches = 0;

  /// Makes [join] throw, like a failed Agora join.
  bool failJoin = false;

  /// Reports [EngineJoined] as soon as [join] is called.
  bool autoJoin = true;

  void emit(VideoEngineEvent event) => _events.add(event);

  @override
  Stream<VideoEngineEvent> get events => _events.stream;

  @override
  Future<void> join({
    required String token,
    required String channel,
    required int uid,
  }) async {
    joins.add((token, channel, uid));
    if (failJoin) throw StateError('join failed');
    inChannel = true;
    if (autoJoin) emit(const EngineJoined());
  }

  @override
  Future<void> leave() async {
    if (inChannel) leaveCount++;
    inChannel = false;
  }

  @override
  Future<void> setMicrophoneMuted(bool muted) async => micMuted = muted;

  @override
  Future<void> setCameraMuted(bool muted) async => cameraMuted = muted;

  @override
  Future<void> setSpeakerphoneOn(bool on) async => speakerOn = on;

  @override
  Future<void> switchCamera() async => cameraSwitches++;

  @override
  Widget buildLocalView() =>
      const ColoredBox(key: Key('local-video'), color: Color(0xFF00FF00));

  @override
  Widget buildRemoteView({required int uid, required String channel}) =>
      ColoredBox(key: Key('remote-video-$uid'), color: const Color(0xFF0000FF));
}

/// Camera/microphone access that tests control.
class FakeCallPermissions extends CallPermissions {
  FakeCallPermissions({this.granted = true});

  bool granted;
  int requests = 0;

  @override
  Future<bool> request() async {
    requests++;
    return granted;
  }
}

/// Records ringtone & notification tone playback calls for tests.
class FakeSoundService implements SoundService {
  int startRingtoneCalls = 0;
  int stopRingtoneCalls = 0;
  int notificationToneCalls = 0;
  bool isRinging = false;

  @override
  Future<void> startRingtone() async {
    startRingtoneCalls++;
    isRinging = true;
  }

  @override
  Future<void> stopRingtone() async {
    stopRingtoneCalls++;
    isRinging = false;
  }

  @override
  Future<void> playNotificationTone() async {
    notificationToneCalls++;
  }
}
