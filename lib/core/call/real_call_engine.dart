import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/widgets.dart';

import '../config/agora_config.dart';
import '../network/chat_log.dart';

/// What the media engine reports about the channel.
sealed class RealCallEngineEvent {
  const RealCallEngineEvent();
}

/// This device joined the Agora channel.
class RealCallJoined extends RealCallEngineEvent {
  const RealCallJoined();
}

/// The partner joined (their video can be shown).
class RealCallRemoteJoined extends RealCallEngineEvent {
  const RealCallRemoteJoined(this.uid);
  final int uid;
}

/// The partner left the channel (the server then ends the call).
class RealCallRemoteLeft extends RealCallEngineEvent {
  const RealCallRemoteLeft(this.uid);
  final int uid;
}

/// The engine could not join or lost the channel.
class RealCallEngineFailed extends RealCallEngineEvent {
  const RealCallEngineFailed(this.message);
  final String message;
}

/// The video side of a real call (Agora). Behind an interface so the call
/// flow can be tested without the SDK.
abstract class RealCallEngine {
  Stream<RealCallEngineEvent> get events;

  /// Joins [channel] with the call's [token] as [uid] and starts the camera
  /// and microphone.
  Future<void> join({
    required String channel,
    required String token,
    required int uid,
  });

  /// Leaves the channel and stops the camera and microphone.
  Future<void> leave();

  Future<void> setMuted(bool muted);
  Future<void> switchCamera();

  /// The camera preview (empty until joined).
  Widget localView();

  /// The partner's video (empty until joined).
  Widget remoteView(int uid);

  Future<void> dispose();
}

/// A connection held behind a partner's video: in the channel, but nothing
/// is published (camera and microphone stay with the video call screen) and
/// nothing remote is played. It reports no [RealCallEngineEvent]s, so the
/// real-call flow never sees it.
abstract class BackgroundCallEngine {
  Future<void> joinBackground({
    required String channel,
    required String token,
    required int uid,
    String partnerId,
  });

  /// Leaves the background connection; a real call's is left alone.
  Future<void> leaveBackground();
}

/// The server's `uidFromId()`: the last 8 hex digits of the Mongo id.
int agoraUidFromId(String id) {
  final tail = id.length > 8 ? id.substring(id.length - 8) : id;
  return int.parse(tail, radix: 16);
}

/// [RealCallEngine] over `agora_rtc_engine` (communication profile, both
/// sides publish camera and microphone).
class AgoraRealCallEngine implements RealCallEngine, BackgroundCallEngine {
  final _events = StreamController<RealCallEngineEvent>.broadcast();
  RtcEngine? _engine;
  String _channel = '';

  /// [_engine] is a [joinBackground] connection.
  bool _background = false;

  /// Who and where the background connection is, for its debug logs.
  String _backgroundPartner = '';
  String _backgroundChannel = '';

  /// Bumped by every [leave], so a background join that is still being set
  /// up knows it was cancelled.
  int _generation = 0;

  /// The release in progress: the native engine is shared, so the next join
  /// waits for it.
  Future<void>? _releasing;

  @override
  Stream<RealCallEngineEvent> get events => _events.stream;

  @override
  Future<void> join({
    required String channel,
    required String token,
    required int uid,
  }) async {
    if (AgoraConfig.appId.isEmpty) {
      ChatLog.log(
        ChatLog.agora,
        'ABORT: Agora App ID is empty, cannot join channel=$channel',
      );
      throw StateError('Video calling is not configured (Agora App ID).');
    }
    await leave();
    _channel = channel;
    ChatLog.log(
      'CALL_AGORA',
      'init appId=configured channel=$channel uid=$uid token=present',
    );
    ChatLog.log(
      ChatLog.agora,
      'engine initialization starting: channel=$channel uid=$uid '
      'tokenLength=${token.length}',
    );
    final engine = createAgoraRtcEngine();
    _engine = engine;
    await engine.initialize(
      const RtcEngineContext(
        appId: AgoraConfig.appId,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ),
    );
    ChatLog.log(ChatLog.agora, 'engine initialized (createAgoraRtcEngine + initialize done)');
    engine.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) {
          ChatLog.log('CALL_AGORA', 'joined channel ${connection.channelId}');
          ChatLog.log(
            ChatLog.agora,
            'onJoinChannelSuccess: channel=${connection.channelId} '
            'localUid=${connection.localUid} elapsedMs=$elapsed',
          );
          _events.add(const RealCallJoined());
        },
        onUserJoined: (connection, remoteUid, elapsed) {
          ChatLog.log('CALL_AGORA', 'remote joined uid=$remoteUid');
          ChatLog.log(
            ChatLog.agora,
            'onUserJoined: remoteUid=$remoteUid channel=${connection.channelId} '
            'elapsedMs=$elapsed',
          );
          _events.add(RealCallRemoteJoined(remoteUid));
        },
        onUserOffline: (connection, remoteUid, reason) {
          ChatLog.log('CALL_AGORA', 'remote left uid=$remoteUid ($reason)');
          ChatLog.log(
            ChatLog.agora,
            'onUserOffline: remoteUid=$remoteUid reason=$reason '
            'channel=${connection.channelId}',
          );
          _events.add(RealCallRemoteLeft(remoteUid));
        },
        onError: (err, msg) {
          ChatLog.log(ChatLog.error, 'agora error $err: $msg');
          ChatLog.log(ChatLog.agora, 'onError: code=$err message=$msg');
        },
        onConnectionStateChanged: (connection, state, reason) {
          ChatLog.log('CALL_AGORA', 'connection $state ($reason)');
          ChatLog.log(
            ChatLog.agora,
            'onConnectionStateChanged: state=$state reason=$reason '
            'channel=${connection.channelId}',
          );
          if (state == ConnectionStateType.connectionStateFailed) {
            _events.add(RealCallEngineFailed('Connection failed ($reason)'));
          }
        },
        onLeaveChannel: (connection, stats) {
          ChatLog.log(
            ChatLog.agora,
            'onLeaveChannel: channel=${connection.channelId} '
            'durationSeconds=${stats.duration}',
          );
        },
        onTokenPrivilegeWillExpire: (connection, expiringToken) {
          ChatLog.log(
            ChatLog.agora,
            'onTokenPrivilegeWillExpire: channel=${connection.channelId}',
          );
        },
      ),
    );
    await engine.enableVideo();
    await engine.startPreview();
    ChatLog.log(
      ChatLog.agora,
      'join channel request -> channel=$channel uid=$uid '
      'role=broadcaster profile=communication',
    );
    try {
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
      ChatLog.log(
        ChatLog.agora,
        'join channel request sent (joinChannel() returned) channel=$channel',
      );
    } catch (e, stack) {
      ChatLog.log(
        ChatLog.agora,
        'join channel request FAILED channel=$channel uid=$uid error=$e',
      );
      ChatLog.failure('agora joinChannel failed', e, stack);
      rethrow;
    }
  }

  @override
  Future<void> joinBackground({
    required String channel,
    required String token,
    required int uid,
    String partnerId = '',
  }) async {
    if (AgoraConfig.appId.isEmpty) {
      throw StateError('Video calling is not configured (Agora App ID).');
    }
    final released = leave();
    final generation = _generation;
    bool cancelled() => generation != _generation;
    await released;
    if (cancelled()) return;
    final engine = createAgoraRtcEngine();
    _engine = engine;
    _background = true;
    _backgroundPartner = partnerId;
    _backgroundChannel = channel;
    void trace(String event) =>
        ChatLog.fakeCall(event, partnerId: partnerId, channel: channel);
    // Cancelled while a step was pending: that step may have revived the
    // released engine. Left alone if another call owns it by now.
    Future<void> discard() async {
      if (_engine == null) await (_releasing = _release(engine));
    }

    await engine.initialize(
      const RtcEngineContext(
        appId: AgoraConfig.appId,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ),
    );
    if (cancelled()) return discard();
    engine.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) => trace(
          'onJoinChannelSuccess localUid=${connection.localUid} '
          'elapsedMs=$elapsed',
        ),
        onLeaveChannel: (connection, stats) =>
            trace('onLeaveChannel durationSeconds=${stats.duration}'),
        onError: (err, msg) => trace('onError code=$err message=$msg'),
        onConnectionStateChanged: (connection, state, reason) {
          trace('connection state=$state reason=$reason');
          if (state == ConnectionStateType.connectionStateFailed &&
              !cancelled()) {
            unawaited(leave());
          }
        },
      ),
    );
    await engine.disableAudio();
    await engine.disableVideo();
    if (cancelled()) return discard();
    trace('joinChannel() called uid=$uid');
    await engine.joinChannel(
      token: token,
      channelId: channel,
      uid: uid,
      options: const ChannelMediaOptions(
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
        channelProfile: ChannelProfileType.channelProfileCommunication,
        publishCameraTrack: false,
        publishMicrophoneTrack: false,
        autoSubscribeAudio: false,
        autoSubscribeVideo: false,
      ),
    );
    if (cancelled()) return discard();
  }

  @override
  Future<void> leaveBackground() async {
    if (_engine == null || _background) await leave();
  }

  @override
  Future<void> leave() {
    _generation++;
    final engine = _engine;
    if (engine == null) return _releasing ?? Future<void>.value();
    _engine = null;
    final background = _background;
    _background = false;
    return _releasing = _release(engine, background: background);
  }

  Future<void> _release(RtcEngine engine, {bool background = false}) async {
    void trace(String event) {
      if (!background) return;
      ChatLog.fakeCall(
        event,
        partnerId: _backgroundPartner,
        channel: _backgroundChannel,
      );
    }

    try {
      trace('leaveChannel() called');
      await engine.leaveChannel();
      trace('leaveChannel() returned');
      await engine.stopPreview();
    } catch (e) {
      ChatLog.failure('agora leave failed', e);
    } finally {
      try {
        await engine.release();
      } catch (e) {
        ChatLog.failure('agora release failed', e);
      }
    }
  }

  @override
  Future<void> setMuted(bool muted) async =>
      _engine?.muteLocalAudioStream(muted);

  @override
  Future<void> switchCamera() async => _engine?.switchCamera();

  @override
  Widget localView() {
    final engine = _engine;
    if (engine == null) return const SizedBox.shrink();
    return AgoraVideoView(
      controller: VideoViewController(
        rtcEngine: engine,
        canvas: const VideoCanvas(uid: 0),
      ),
    );
  }

  @override
  Widget remoteView(int uid) {
    final engine = _engine;
    if (engine == null) return const SizedBox.shrink();
    return AgoraVideoView(
      controller: VideoViewController.remote(
        rtcEngine: engine,
        canvas: VideoCanvas(uid: uid),
        connection: RtcConnection(channelId: _channel),
      ),
    );
  }

  @override
  Future<void> dispose() async {
    await leave();
    await _events.close();
  }
}
