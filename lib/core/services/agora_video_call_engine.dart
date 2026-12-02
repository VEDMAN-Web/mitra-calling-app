import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'video_call_engine.dart';

/// [VideoCallEngine] on the Agora RTC SDK.
///
/// The engine is created when a call is joined and released when it ends,
/// so there is never more than one instance and nothing holds the camera or
/// microphone between calls.
class AgoraVideoCallEngine implements VideoCallEngine {
  AgoraVideoCallEngine({required this.appId});

  final String appId;

  RtcEngine? _engine;

  // Reused across rebuilds so the video surfaces aren't recreated.
  VideoViewController? _local;
  final Map<int, VideoViewController> _remotes = {};
  final StreamController<VideoEngineEvent> _events =
      StreamController.broadcast();

  static const String _failedMessage =
      'The call connection failed. Please try again.';
  static const String _tokenMessage =
      'The call session expired. Please ask the user to call again.';

  @override
  Stream<VideoEngineEvent> get events => _events.stream;

  @override
  Future<void> join({
    required String token,
    required String channel,
    required int uid,
  }) async {
    await leave();
    final engine = createAgoraRtcEngine();
    _engine = engine;
    try {
      await engine.initialize(
        RtcEngineContext(
          appId: appId,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );
      engine.registerEventHandler(_handler());
      await engine.enableVideo();
      await engine.setDefaultAudioRouteToSpeakerphone(true);
      await engine.startPreview();
      await engine.joinChannel(
        token: token,
        channelId: channel,
        uid: uid,
        options: const ChannelMediaOptions(
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          channelProfile: ChannelProfileType.channelProfileCommunication,
          publishCameraTrack: true,
          publishMicrophoneTrack: true,
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
        ),
      );
    } catch (e) {
      _log('join failed: $e');
      await leave();
      rethrow;
    }
  }

  RtcEngineEventHandler _handler() => RtcEngineEventHandler(
    onJoinChannelSuccess: (connection, elapsed) {
      _log('joined ${connection.channelId}');
      _add(const EngineJoined());
    },
    onUserJoined: (connection, remoteUid, elapsed) {
      _log('remote joined $remoteUid');
      _add(EngineRemoteJoined(remoteUid));
    },
    onUserOffline: (connection, remoteUid, reason) {
      _log('remote left $remoteUid ($reason)');
      _add(
        EngineRemoteLeft(
          remoteUid,
          dropped: reason == UserOfflineReasonType.userOfflineDropped,
        ),
      );
    },
    onConnectionStateChanged: (connection, state, reason) {
      _log('connection $state ($reason)');
      switch (state) {
        case ConnectionStateType.connectionStateReconnecting:
          _add(const EngineReconnecting());
        case ConnectionStateType.connectionStateConnected:
          _add(const EngineReconnected());
        case ConnectionStateType.connectionStateFailed:
          _add(
            EngineFailed(
              _isTokenProblem(reason) ? _tokenMessage : _failedMessage,
            ),
          );
        case _:
          break;
      }
    },
    // No token-renewal API exists, so an expiring token ends the call.
    onRequestToken: (connection) => _add(const EngineFailed(_tokenMessage)),
    onError: (err, msg) => _log('error $err $msg'),
  );

  static bool _isTokenProblem(ConnectionChangedReasonType reason) =>
      reason == ConnectionChangedReasonType.connectionChangedInvalidToken ||
      reason == ConnectionChangedReasonType.connectionChangedTokenExpired;

  @override
  Future<void> leave() async {
    final engine = _engine;
    _engine = null;
    _local = null;
    _remotes.clear();
    if (engine == null) return;
    try {
      await engine.leaveChannel();
      await engine.stopPreview();
    } catch (e) {
      _log('leave: $e');
    } finally {
      await engine.release();
    }
  }

  @override
  Future<void> setMicrophoneMuted(bool muted) async =>
      _engine?.muteLocalAudioStream(muted);

  @override
  Future<void> setSpeakerphoneOn(bool on) async =>
      _engine?.setEnableSpeakerphone(on);

  @override
  Future<void> switchCamera() async => _engine?.switchCamera();

  @override
  Widget buildLocalView() {
    final engine = _engine;
    if (engine == null) return const SizedBox.shrink();
    return AgoraVideoView(
      controller: _local ??= VideoViewController(
        rtcEngine: engine,
        canvas: const VideoCanvas(uid: 0),
      ),
    );
  }

  @override
  Widget buildRemoteView({required int uid, required String channel}) {
    final engine = _engine;
    if (engine == null) return const SizedBox.shrink();
    return AgoraVideoView(
      controller: _remotes[uid] ??= VideoViewController.remote(
        rtcEngine: engine,
        canvas: VideoCanvas(uid: uid),
        connection: RtcConnection(channelId: channel),
      ),
    );
  }

  void _add(VideoEngineEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  void _log(String message) {
    if (kDebugMode) debugPrint('[agora] $message');
  }
}
