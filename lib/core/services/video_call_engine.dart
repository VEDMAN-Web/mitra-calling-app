import 'package:flutter/widgets.dart';

/// Something the video engine reports during a call.
sealed class VideoEngineEvent {
  const VideoEngineEvent();
}

/// This device joined the channel.
class EngineJoined extends VideoEngineEvent {
  const EngineJoined();
}

/// The caller's video/audio arrived.
class EngineRemoteJoined extends VideoEngineEvent {
  const EngineRemoteJoined(this.uid);
  final int uid;
}

/// The caller left the channel. [dropped] means their connection was lost
/// rather than them leaving.
class EngineRemoteLeft extends VideoEngineEvent {
  const EngineRemoteLeft(this.uid, {required this.dropped});
  final int uid;
  final bool dropped;
}

/// The network dropped and the engine is reconnecting.
class EngineReconnecting extends VideoEngineEvent {
  const EngineReconnecting();
}

/// Back after [EngineReconnecting].
class EngineReconnected extends VideoEngineEvent {
  const EngineReconnected();
}

/// The caller muted or unmuted their camera (Agora fallback).
class EngineRemoteVideoMuted extends VideoEngineEvent {
  const EngineRemoteVideoMuted(this.uid, {required this.muted});
  final int uid;
  final bool muted;
}

/// The call can't continue (connection failed, token rejected or expired).
class EngineFailed extends VideoEngineEvent {
  const EngineFailed(this.message);
  final String message;
}

/// Plays one video call. [AgoraVideoCallEngine] is the real one; tests use
/// a fake. Only one call runs at a time: [join] starts the engine and
/// [leave] releases it.
abstract class VideoCallEngine {
  Stream<VideoEngineEvent> get events;

  /// Starts the camera and joins [channel] as [uid] with [token].
  Future<void> join({
    required String token,
    required String channel,
    required int uid,
  });

  /// Leaves the channel and releases the camera, microphone and engine.
  /// Safe to call when not in a call.
  Future<void> leave();

  Future<void> setMicrophoneMuted(bool muted);
  Future<void> setCameraMuted(bool muted);
  Future<void> setSpeakerphoneOn(bool on);
  Future<void> switchCamera();

  /// This device's camera preview.
  Widget buildLocalView();

  /// The caller's video.
  Widget buildRemoteView({required int uid, required String channel});
}
