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

  /// Joins [channel] only to watch: subscribes to the publisher's audio and
  /// video and never opens this device's camera or microphone (the video call
  /// screen owns both).
  Future<void> joinAsViewer({
    required String channel,
    required String token,
    required int uid,
  });

  /// Leaves a [joinAsViewer] connection; a real call's is left alone.
  Future<void> leaveViewer();

  /// Silences (or restores) what the partner is heard saying.
  Future<void> setRemoteAudioMuted(bool muted);

  Future<void> setMuted(bool muted);
  Future<void> switchCamera();
  Future<void> setVideoEnabled(bool enabled) async {}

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

/// Background Agora RTC connection for Direct Video calls (`isDirectVideo: true`):
/// joins the channel and emits [RealCallJoined] (so `call:joined` triggers
/// server billing), while keeping loudspeaker audio active for `video_player`
/// and remote Agora audio muted.
abstract class DirectVideoCallEngine {
  Future<void> joinDirectVideo({
    required String channel,
    required String token,
    required int uid,
  });
}

/// The server's `uidFromId()`: the last 8 hex digits of the Mongo id.
int agoraUidFromId(String id) {
  final tail = id.length > 8 ? id.substring(id.length - 8) : id;
  return int.parse(tail, radix: 16);
}

/// [RealCallEngine] over `agora_rtc_engine` (communication profile, both
/// sides publish camera and microphone).
class AgoraRealCallEngine
    implements RealCallEngine, BackgroundCallEngine, DirectVideoCallEngine {
  final _events = StreamController<RealCallEngineEvent>.broadcast();
  RtcEngine? _engine;
  String _channel = '';

  /// [_engine] is a [joinBackground] connection.
  bool _background = false;

  /// [_engine] is a [joinAsViewer] connection.
  bool _viewer = false;

  /// Latest requested local mute state, so post-join setup never unmutes a
  /// call that was muted (e.g. microphone permission not granted).
  bool _localMuted = false;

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

  Future<void> _safeAudioStep(String label, Future<void> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      ChatLog.log(ChatLog.agora, 'non-fatal audio step "$label" failed: $e');
    }
  }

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
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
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
          // Configure audio routing & subscription only after joining the channel
          // to prevent AgoraRtcException (-3/-4) before join completes.
          unawaited(
            _safeAudioStep(
              'real post-join setEnableSpeakerphone(true)',
              () => engine.setEnableSpeakerphone(true),
            ),
          );
          unawaited(
            _safeAudioStep(
              'real post-join muteAllRemoteAudioStreams(false)',
              () => engine.muteAllRemoteAudioStreams(false),
            ),
          );
          unawaited(
            _safeAudioStep(
              'real post-join muteLocalAudioStream($_localMuted)',
              () => engine.muteLocalAudioStream(_localMuted),
            ),
          );
          _events.add(const RealCallJoined());
        },
        onUserJoined: (connection, remoteUid, elapsed) {
          ChatLog.log('CALL_AGORA', 'remote joined uid=$remoteUid');
          ChatLog.log(
            ChatLog.agora,
            'onUserJoined: remoteUid=$remoteUid channel=${connection.channelId} '
            'elapsedMs=$elapsed — remote video track should render now',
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
        onRemoteVideoStateChanged: (connection, remoteUid, state, reason, elapsed) {
          ChatLog.log(
            ChatLog.agora,
            'onRemoteVideoStateChanged: remoteUid=$remoteUid state=$state '
            'reason=$reason channel=${connection.channelId}',
          );
        },
        onRemoteAudioStateChanged:
            (connection, remoteUid, state, reason, elapsed) {
              ChatLog.log(
                ChatLog.agora,
                'onRemoteAudioStateChanged: remoteUid=$remoteUid state=$state '
                'reason=$reason channel=${connection.channelId}',
              );
            },
        onLocalAudioStateChanged: (connection, state, reason) {
          ChatLog.log(
            ChatLog.agora,
            'onLocalAudioStateChanged: state=$state reason=$reason '
            'channel=${connection.channelId}',
          );
        },
        onAudioRoutingChanged: (routing) {
          ChatLog.log(ChatLog.agora, 'onAudioRoutingChanged: routing=$routing');
        },
        onRtcStats: (connection, stats) {
          // Log once per 5-second interval (stats fires every 2 s).
          if (stats.duration != null && stats.duration! % 5 == 0) {
            ChatLog.log(
              ChatLog.agora,
              'onRtcStats: txKBitRate=${stats.txKBitRate} '
              'rxKBitRate=${stats.rxKBitRate} '
              'userCount=${stats.userCount} '
              'channel=${connection.channelId}',
            );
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
    await _safeAudioStep('real enableAudio', engine.enableAudio);
    await _safeAudioStep(
      'real enableLocalAudio(true)',
      () => engine.enableLocalAudio(true),
    );
    await _safeAudioStep('real enableVideo', engine.enableVideo);
    await _safeAudioStep('real startPreview', engine.startPreview);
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
  Future<void> joinAsViewer({
    required String channel,
    required String token,
    required int uid,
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
    _viewer = true;
    _channel = channel;
    // Cancelled while a step was pending: that step may have revived the
    // released engine. Left alone if another call owns it by now.
    Future<void> discard() async {
      if (_engine == null) await (_releasing = _release(engine));
    }

    // Live broadcasting: what Agora Cloud Player (the publisher) requires.
    await engine.initialize(
      const RtcEngineContext(
        appId: AgoraConfig.appId,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
      ),
    );
    if (cancelled()) return discard();
    engine.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) {
          if (cancelled()) return;
          ChatLog.log('CALL_AGORA', 'viewer joined ${connection.channelId}');
          unawaited(
            _safeAudioStep(
              'viewer post-join setEnableSpeakerphone(true)',
              () => engine.setEnableSpeakerphone(true),
            ),
          );
          unawaited(
            _safeAudioStep(
              'viewer post-join muteAllRemoteAudioStreams(false)',
              () => engine.muteAllRemoteAudioStreams(false),
            ),
          );
          _events.add(const RealCallJoined());
        },
        onUserJoined: (connection, remoteUid, elapsed) =>
            ChatLog.log('CALL_AGORA', 'publisher joined uid=$remoteUid'),
        onUserOffline: (connection, remoteUid, reason) {
          if (cancelled()) return;
          ChatLog.log('CALL_AGORA', 'publisher left uid=$remoteUid ($reason)');
          _events.add(RealCallRemoteLeft(remoteUid));
        },
        // Reported only once video is really arriving, so a publisher that
        // joins without a stream never counts.
            onRemoteVideoStateChanged:
                (connection, remoteUid, state, reason, elapsed) {
                  if (cancelled()) return;
                  ChatLog.log(
                    'CALL_AGORA',
                    'publisher video uid=$remoteUid $state ($reason)',
                  );
                  if (state == RemoteVideoState.remoteVideoStateStarting ||
                      state == RemoteVideoState.remoteVideoStateDecoding) {
                    _events.add(RealCallRemoteJoined(remoteUid));
                  }
                },
        onRemoteAudioStateChanged:
            (connection, remoteUid, state, reason, elapsed) {
              if (cancelled()) return;
              ChatLog.log(
                ChatLog.agora,
                'viewer onRemoteAudioStateChanged: uid=$remoteUid state=$state '
                'reason=$reason',
              );
            },
        onAudioRoutingChanged: (routing) {
          if (cancelled()) return;
          ChatLog.log(
            ChatLog.agora,
            'viewer onAudioRoutingChanged: routing=$routing',
          );
        },
        onError: (err, msg) =>
            ChatLog.log(ChatLog.error, 'agora error $err: $msg'),
        onConnectionStateChanged: (connection, state, reason) {
          if (cancelled()) return;
          ChatLog.log('CALL_AGORA', 'viewer connection $state ($reason)');
          if (state == ConnectionStateType.connectionStateFailed) {
            _events.add(RealCallEngineFailed('Connection failed ($reason)'));
          }
        },
      ),
    );
    await _safeAudioStep('viewer enableAudio', engine.enableAudio);
    await engine.enableVideo();
    await engine.enableLocalVideo(false);
    await engine.enableLocalAudio(false);
    if (cancelled()) return discard();
    await engine.joinChannel(
      token: token,
      channelId: channel,
      uid: uid,
      options: const ChannelMediaOptions(
        clientRoleType: ClientRoleType.clientRoleAudience,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
        publishCameraTrack: false,
        publishMicrophoneTrack: false,
        autoSubscribeAudio: true,
        autoSubscribeVideo: true,
      ),
    );
    if (cancelled()) return discard();
  }

  @override
  Future<void> joinDirectVideo({
    required String channel,
    required String token,
    required int uid,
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
    _viewer = true;
    _channel = channel;
    Future<void> discard() async {
      if (_engine == null) await (_releasing = _release(engine));
    }

    ChatLog.log(
      ChatLog.agora,
      'direct-video initialize channel=$channel uid=$uid',
    );
    await engine.initialize(
      const RtcEngineContext(
        appId: AgoraConfig.appId,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
      ),
    );
    if (cancelled()) {
      ChatLog.log(ChatLog.agora, 'direct-video cancelled after initialize');
      return discard();
    }
    engine.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) {
          if (cancelled()) return;
          ChatLog.log(
            'CALL_AGORA',
            'direct-video onJoinChannelSuccess channel=${connection.channelId} '
            'localUid=${connection.localUid} elapsedMs=$elapsed',
          );
          _events.add(const RealCallJoined());
        },
        onError: (err, msg) {
          ChatLog.log(ChatLog.error, 'agora direct-video onError $err: $msg');
          ChatLog.log(
            ChatLog.agora,
            'direct-video onError: code=$err message=$msg',
          );
        },
        onTokenPrivilegeWillExpire: (connection, token) {
          ChatLog.log(
            ChatLog.agora,
            'direct-video onTokenPrivilegeWillExpire channel=${connection.channelId}',
          );
        },
        onRequestToken: (connection) {
          ChatLog.log(
            ChatLog.agora,
            'direct-video onRequestToken channel=${connection.channelId}',
          );
        },
        onConnectionStateChanged: (connection, state, reason) {
          if (cancelled()) return;
          ChatLog.log('CALL_AGORA', 'direct-video connection $state ($reason)');
          if (state == ConnectionStateType.connectionStateFailed) {
            _events.add(RealCallEngineFailed('Connection failed ($reason)'));
          }
        },
      ),
    );
    // Disable Agora's audio engine in Direct Video mode so it never puts
    // Android AudioManager into MODE_IN_COMMUNICATION or steals audio focus
    // from video_player (which owns partner playback audio here).
    await _safeAudioStep('direct-video disableAudio', engine.disableAudio);
    await _safeAudioStep('direct-video enableVideo', engine.enableVideo);
    await _safeAudioStep(
      'direct-video enableLocalVideo(false)',
      () => engine.enableLocalVideo(false),
    );
    if (cancelled()) {
      ChatLog.log(ChatLog.agora, 'direct-video cancelled before joinChannel');
      return discard();
    }
    ChatLog.log(
      ChatLog.agora,
      'direct-video joinChannel channel=$channel uid=$uid '
      '(audience, audio disabled so media player owns speaker output)',
    );
    await engine.joinChannel(
      token: token,
      channelId: channel,
      uid: uid,
      options: const ChannelMediaOptions(
        clientRoleType: ClientRoleType.clientRoleAudience,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
        publishCameraTrack: false,
        publishMicrophoneTrack: false,
        autoSubscribeAudio: false,
        autoSubscribeVideo: false,
      ),
    );
    if (cancelled()) {
      ChatLog.log(ChatLog.agora, 'direct-video cancelled after joinChannel');
      return discard();
    }
  }

  @override
  Future<void> leaveViewer() async {
    if (_viewer) await leave();
  }

  @override
  Future<void> setRemoteAudioMuted(bool muted) async {
    final engine = _engine;
    if (engine == null) return;
    await _safeAudioStep(
      'muteAllRemoteAudioStreams($muted)',
      () => engine.muteAllRemoteAudioStreams(muted),
    );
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
        ChatLog.fakeCall('🔵 AGORA ENGINE: $event', partnerId: partnerId, channel: channel);
    // Cancelled while a step was pending: that step may have revived the
    // released engine. Left alone if another call owns it by now.
    Future<void> discard() async {
      if (_engine == null) await (_releasing = _release(engine));
    }

    trace('Initializing Agora RTC Engine...');
    await engine.initialize(
      const RtcEngineContext(
        appId: AgoraConfig.appId,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
      ),
    );
    if (cancelled()) return discard();
    
    trace('Registering event handlers (connection monitoring active)');
    engine.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) => trace(
          '🟢 onJoinChannelSuccess - CHANNEL JOINED! localUid=${connection.localUid} elapsedMs=$elapsed',
        ),
        onLeaveChannel: (connection, stats) =>
            trace('onLeaveChannel durationSeconds=${stats.duration}'),
        onError: (err, msg) => trace('⚠️ onError code=$err message=$msg'),
        onConnectionStateChanged: (connection, state, reason) {
          trace('Connection state changed: $state (reason: $reason)');
          if (state == ConnectionStateType.connectionStateFailed &&
              !cancelled()) {
            trace('🔴 Connection FAILED - leaving channel');
            unawaited(leave());
          }
        },
      ),
    );
    
    trace('Disabling audio and video (background connection - receive only)');
    await engine.disableAudio();
    await engine.disableVideo();
    if (cancelled()) return discard();
    
    trace('Calling joinChannel() - Agora connection starting with uid=$uid');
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
    trace('joinChannel() returned - waiting for onJoinChannelSuccess event...');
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
    _viewer = false;
    _localMuted = false;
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
  Future<void> setMuted(bool muted) async {
    _localMuted = muted;
    final engine = _engine;
    if (engine == null) return;
    await _safeAudioStep(
      'muteLocalAudioStream($muted)',
      () => engine.muteLocalAudioStream(muted),
    );
  }

  @override
  Future<void> switchCamera() async => _engine?.switchCamera();

  @override
  Future<void> setVideoEnabled(bool enabled) async {
    final engine = _engine;
    if (engine == null) return;
    await _safeAudioStep(
      'muteLocalVideoStream(${!enabled})',
      () => engine.muteLocalVideoStream(!enabled),
    );
    await _safeAudioStep(
      'enableLocalVideo($enabled)',
      () => engine.enableLocalVideo(enabled),
    );
    if (enabled) {
      await _safeAudioStep('startPreview', engine.startPreview);
    }
  }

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
