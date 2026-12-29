import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../crash/crash_reporter.dart';
import '../utils/agora_debug_log.dart';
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
    logAgoraPartner(
      'engine.join() starting — appId=${_maskedAppId()} channel="$channel" '
      'uid=$uid token=${token.isEmpty ? 'EMPTY' : '${token.length} chars'}',
    );
    await leave();
    final engine = createAgoraRtcEngine();
    _engine = engine;
    try {
      logAgoraPartner('initializing RtcEngine (channelProfile=communication)');
      await engine.initialize(
        RtcEngineContext(
          appId: appId,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );
      logAgoraPartner('RtcEngine initialized OK');
      engine.registerEventHandler(_handler());
      await engine.enableVideo();
      await engine.setDefaultAudioRouteToSpeakerphone(true);
      await engine.startPreview();
      logAgoraPartner(
        'calling joinChannel: channel="$channel" uid=$uid '
        'role=broadcaster publishCamera=true publishMic=true',
      );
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
      logAgoraPartner(
        'joinChannel() request sent for channel="$channel" — waiting for '
        'onJoinChannelSuccess/onError',
      );
    } catch (e, s) {
      logAgoraPartner('join() THREW for channel="$channel": $e');
      _log('join failed: $e');
      CrashReporter.instance.recordNonFatal(
        e,
        s,
        reason: 'agora_join_failed',
      );
      await leave();
      rethrow;
    }
  }

  /// Masked so a real build id is never fully printed to logs.
  String _maskedAppId() =>
      appId.length <= 6 ? appId : '${appId.substring(0, 6)}…';

  RtcEngineEventHandler _handler() => RtcEngineEventHandler(
    onJoinChannelSuccess: (connection, elapsed) {
      logAgoraPartner(
        'onJoinChannelSuccess — channel="${connection.channelId}" '
        'localUid=${connection.localUid} elapsed=${elapsed}ms',
      );
      _log('joined ${connection.channelId}');
      _add(const EngineJoined());
    },
    onUserJoined: (connection, remoteUid, elapsed) {
      logAgoraPartner(
        'onUserJoined — remoteUid=$remoteUid channel="${connection.channelId}" '
        'elapsed=${elapsed}ms',
      );
      _log('remote joined $remoteUid');
      _add(EngineRemoteJoined(remoteUid));
    },
    onUserOffline: (connection, remoteUid, reason) {
      logAgoraPartner('onUserOffline — remoteUid=$remoteUid reason=$reason');
      _log('remote left $remoteUid ($reason)');
      _add(
        EngineRemoteLeft(
          remoteUid,
          dropped: reason == UserOfflineReasonType.userOfflineDropped,
        ),
      );
    },
    onUserMuteVideo: (connection, remoteUid, muted) {
      logAgoraPartner('onUserMuteVideo — remoteUid=$remoteUid muted=$muted');
      _add(EngineRemoteVideoMuted(remoteUid, muted: muted));
    },
    onRemoteVideoStateChanged:
        (connection, remoteUid, state, reason, elapsed) {
          if (state == RemoteVideoState.remoteVideoStateStopped &&
              reason == RemoteVideoStateReason.remoteVideoStateReasonRemoteMuted) {
            _add(EngineRemoteVideoMuted(remoteUid, muted: true));
          } else if (state == RemoteVideoState.remoteVideoStateDecoding &&
              reason ==
                  RemoteVideoStateReason.remoteVideoStateReasonRemoteUnmuted) {
            _add(EngineRemoteVideoMuted(remoteUid, muted: false));
          }
        },
    onConnectionStateChanged: (connection, state, reason) {
      logAgoraPartner('onConnectionStateChanged — state=$state reason=$reason');
      _log('connection $state ($reason)');
      switch (state) {
        case ConnectionStateType.connectionStateReconnecting:
          _add(const EngineReconnecting());
        case ConnectionStateType.connectionStateConnected:
          _add(const EngineReconnected());
        case ConnectionStateType.connectionStateFailed:
          logAgoraPartner(
            'connection FAILED — reason=$reason '
            'tokenProblem=${_isTokenProblem(reason)}',
          );
          CrashReporter.instance.recordNonFatal(
            StateError('Agora connection failed: $reason'),
            StackTrace.current,
            reason: 'agora_connection_failed',
          );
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
    onRequestToken: (connection) {
      logAgoraPartner(
        'onRequestToken — the Agora token was rejected/expired for '
        'channel="${connection.channelId}", ending the call',
      );
      _add(const EngineFailed(_tokenMessage));
    },
    onTokenPrivilegeWillExpire: (connection, token) => logAgoraPartner(
      'onTokenPrivilegeWillExpire — channel="${connection.channelId}" '
      '(no renewal is implemented; the call will end when it actually '
      'expires)',
    ),
    onLeaveChannel: (connection, stats) => logAgoraPartner(
      'onLeaveChannel — channel="${connection.channelId}" '
      'durationMs=${stats.duration}',
    ),
    onError: (err, msg) {
      logAgoraPartner('onError — code=$err message="$msg"');
      _log('error $err $msg');
    },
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
    logAgoraPartner('leave() — leaving the channel and releasing the engine');
    try {
      await engine.leaveChannel();
      await engine.stopPreview();
    } catch (e) {
      logAgoraPartner('leave() error while leaving/stopping preview: $e');
      _log('leave: $e');
    } finally {
      await engine.release();
    }
  }

  @override
  Future<void> setMicrophoneMuted(bool muted) async =>
      _engine?.muteLocalAudioStream(muted);

  @override
  Future<void> setCameraMuted(bool muted) async =>
      _engine?.muteLocalVideoStream(muted);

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
