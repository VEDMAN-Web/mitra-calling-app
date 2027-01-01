import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/call/real_call_engine.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/media/microphone_service.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/chat_log.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../core/network/token_manager.dart';
import '../../../core/payments/payment_checkout.dart';
import '../../../core/permissions/permission_service.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/ring_stage.dart';
import '../../../data/models/call_emoji.dart';
import '../../../data/models/call_token.dart';
import '../../../data/models/diamond_balance_response.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/free_call_repository.dart';
import '../../../data/repositories/permission_repository.dart';
import '../../../data/repositories/real_call_repository.dart';
import '../../../data/repositories/safety_repository.dart';
import '../../partner_safety/view/partner_safety_sheet.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import 'call_emoji_overlay.dart';
import 'continue_call_dialog.dart';

/// Plays a partner's direct `videoUrl` full-screen on [VideoCallScreen],
/// replacing the legacy Agora Cloud Player stream. Behind an interface so
/// widget tests can exercise direct-video playback without a platform codec.
abstract class DirectVideoPlayer {
  Future<void> initialize();
  Future<void> play();
  Future<void> pause();
  Future<void> setLooping(bool looping);
  Future<void> setVolume(double volume);
  void addListener(VoidCallback listener);
  void removeListener(VoidCallback listener);
  bool get hasError;
  String? get errorDescription;
  double get volume;
  bool get isPlaying;
  Widget buildView();
  Future<void> dispose();
}

typedef DirectVideoPlayerFactory = DirectVideoPlayer Function(String url);

class _NetworkDirectVideoPlayer implements DirectVideoPlayer {
  _NetworkDirectVideoPlayer(String url)
    : _controller = VideoPlayerController.networkUrl(
        Uri.parse(url),
        // The app itself holds Android's audio focus during these calls (see
        // `_prepareDirectAudioFocus`) and asks for it again once Agora has
        // joined. A player that also managed the focus lost it at that
        // moment and stopped, which froze the video when Agora joined after
        // the video had started (typically the first call after installing).
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      ) {
    _controller.addListener(_keepPlaying);
  }

  final VideoPlayerController _controller;

  /// The call wants the video running.
  bool _wantsPlay = false;
  bool _resuming = false;

  /// Starts the video again if anything (a sound, a phone event) stopped it.
  void _keepPlaying() {
    final v = _controller.value;
    if (!_wantsPlay ||
        _resuming ||
        !v.isInitialized ||
        v.isPlaying ||
        v.isBuffering ||
        v.hasError) {
      return;
    }
    _resuming = true;
    Future<void>(() async {
      try {
        if (_wantsPlay) await _controller.play();
      } catch (_) {
        // The next change tries again.
      } finally {
        _resuming = false;
      }
    });
  }

  @override
  Future<void> initialize() => _controller.initialize();

  @override
  Future<void> play() {
    _wantsPlay = true;
    return _controller.play();
  }

  @override
  Future<void> pause() {
    _wantsPlay = false;
    return _controller.pause();
  }

  @override
  Future<void> setLooping(bool looping) => _controller.setLooping(looping);

  @override
  Future<void> setVolume(double volume) => _controller.setVolume(volume);

  @override
  void addListener(VoidCallback listener) => _controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _controller.removeListener(listener);

  @override
  bool get hasError => _controller.value.hasError;

  @override
  String? get errorDescription => _controller.value.errorDescription;

  @override
  double get volume => _controller.value.volume;

  @override
  bool get isPlaying => _controller.value.isPlaying;

  @override
  Widget buildView() {
    final size = _controller.value.size;
    if (size.width > 0 && size.height > 0) {
      return Stack(
        fit: StackFit.expand,
        children: [
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: VideoPlayer(_controller),
            ),
          ),
          // Slow internet: say so instead of looking frozen.
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (_, v, _) => v.isBuffering
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      );
    }
    return AspectRatio(
      aspectRatio: _controller.value.aspectRatio > 0
          ? _controller.value.aspectRatio
          : 9 / 16,
      child: VideoPlayer(_controller),
    );
  }

  @override
  Future<void> dispose() {
    _wantsPlay = false;
    _controller.removeListener(_keepPlaying);
    return _controller.dispose();
  }
}

/// A video call whose partner video plays from `videoUrl` via `video_player`
/// (`isDirectVideo: true`) while keeping an Agora RTC session active in the
/// background (or legacy Agora Cloud Player when no `videoUrl` is supplied).
/// Your front camera is in a small window, with a running timer and Speaker /
/// Flip / Mute / End. It closes when `call:ended` arrives, End is pressed, or
/// [maxCallDuration] expires.
class VideoCallScreen extends StatefulWidget {
  const VideoCallScreen({
    super.key,
    required this.profile,
    required this.onEnd,
    required this.onPlaybackStarted,
    required this.onPlaybackFailed,
    this.initialToken,
    this.initiatedBy = CallerRole.user,
    this.onServerEnded,
    this.onDiamondBalanceUpdated,
    this.onAllVideosWatched,
    this.onNoUnwatchedVideos,
    this.onInsufficientDiamonds,
    this.onPlaybackError,
    this.microphone,
    this.agoraEngine,
    this.directVideoPlayerFactory,
    this.publisherTimeout = const Duration(seconds: 20),
    this.maxCallDuration,
    this.continuePromptTimeout = const Duration(seconds: 15),
    this.isFreeCall = false,
    this.onFreeTimeOver,
    this.openPurchaseDialog,
  });

  final ProfileModel profile;

  /// Pre-fetched token from `POST /api/calls/agora-token` (Cases 4 & 5); when
  /// omitted, this screen fetches it itself.
  final CallToken? initialToken;

  /// Who initiated the call (`'partner'` for incoming recorded calls, `'user'`
  /// for user-initiated fallback calls), sent to `POST /api/calls/agora-token`.
  final CallerRole initiatedBy;

  /// End was pressed, or the video finished.
  final VoidCallback onEnd;

  /// Server ended the call (`call:ended` with `reason` and `durationSeconds`).
  final void Function(String reason, int durationSeconds)? onServerEnded;

  /// Live balance update from `call:diamonds_deducted`.
  final ValueChanged<int>? onDiamondBalanceUpdated;

  /// Called when `POST /api/calls/agora-token` reports `allVideosWatched`.
  final VoidCallback? onAllVideosWatched;

  /// Called when `POST /api/calls/agora-token` returns 404
  /// `"No unwatched videos remaining"`.
  final VoidCallback? onNoUnwatchedVideos;

  /// Called when `POST /api/calls/agora-token` returns 402 (insufficient
  /// diamonds).
  final VoidCallback? onInsufficientDiamonds;

  /// Called instead of [onPlaybackFailed] when the server supplied a specific
  /// error message (e.g. HTTP 403/404/409).
  final ValueChanged<String>? onPlaybackError;

  /// The partner video started (called once).
  final VoidCallback onPlaybackStarted;

  /// The stream never started (no token, no join, no publisher, or video error).
  final VoidCallback onPlaybackFailed;

  /// The microphone used while unmuted (tests pass a fake).
  final MicrophoneService? microphone;

  /// The Agora engine (tests pass a fake).
  final RealCallEngine? agoraEngine;

  /// Optional factory for [DirectVideoPlayer] (tests pass a fake).
  final DirectVideoPlayerFactory? directVideoPlayerFactory;

  /// How long to wait for the legacy publisher before giving up.
  final Duration publisherTimeout;

  /// Active call duration limit (59 s before displaying the Continue Call
  /// dialog for normal video calls). A free call has its own limit,
  /// [FreeCallRepository.callSeconds] of video.
  final Duration? maxCallDuration;

  /// Timeout waiting for a decision on the 59 s Continue Call dialog.
  final Duration continuePromptTimeout;

  /// True when this call is one of the newly registered user's free calls.
  final bool isFreeCall;

  /// The free seconds are used up (called instead of [onEnd]).
  final VoidCallback? onFreeTimeOver;

  /// Optional override for the Purchase Diamonds dialog (used in widget tests).
  final Future<int?> Function(BuildContext context)? openPurchaseDialog;

  @override
  State<VideoCallScreen> createState() => _VideoCallViewState();
}

class _VideoCallViewState extends State<VideoCallScreen>
    with WidgetsBindingObserver {
  // Call timer, counting from the moment the video plays.
  Timer? _ticker;
  int _elapsed = 0;

  // The partner's stream.
  late final RealCallEngine _agoraEngine;
  StreamSubscription<RealCallEngineEvent>? _agoraEvents;
  StreamSubscription<CallSocketEvent>? _callSocketEvents;
  Timer? _publisherTimer;
  Timer? _maxDurationTimer;

  late final DiscoverRepository _repository;

  late final RealCallRepository _calls;

  /// This call's id, publisher, and billing interval, from the token.
  String? _callId;
  int? _publisherUid;
  int? _intervalSeconds;
  bool _endedByServer = false;
  bool _endSent = false;
  bool _publisherStopped = false;
  bool _ended = false;
  bool _isDirectVideo = false;
  bool _joinedChannel = false;
  DirectVideoPlayer? _directVideoPlayer;
  bool _directVideoDisposed = false;
  int _nextVideoSeq = 0;

  // Unified timer visibility & low-diamond warning state.
  bool? _serverShowTimer;
  int? _diamondBalance;
  int _lowDiamondThreshold = 20;
  final bool _lowDiamondDialogOpen = false;
  ValueNotifier<bool>? _lowDiamondCancelSignal;

  /// The publisher's video; null until it joins.
  Widget? _partnerView;
  bool _playbackStarted = false;

  /// The stream finished or failed: nothing more is reported.
  bool _videoDone = false;

  // Own camera.
  List<CameraDescription> _cameras = const [];
  CameraController? _camera;
  CameraDescription? _lastCameraDescription;
  bool _cameraAllowed = false;
  bool _cameraUnavailable = false;
  bool _cameraOff = false;
  bool _switchingCamera = false;

  // Own microphone: really open while unmuted, closed while muted.
  late final MicrophoneService _mic = widget.microphone ?? MicrophoneService();
  bool _micAllowed = false;

  // Controls.
  bool _muted = true;
  final bool _speakerOn = true;

  bool _closed = false;
  bool _requestingPermissions = false;
  Timer? _backgroundEndTimer;
  DateTime? _lastPermissionEndedAt;
  bool _continueDialogOpen = false;
  ValueNotifier<bool>? _continueCancelSignal;
  final CallEmojiOverlayController _emojiController =
      CallEmojiOverlayController();
  List<CallEmoji> _emojis = const [];
  bool _emojiPickerOpen = false;
  Timer? _emojiAutoHideTimer;
  DateTime? _lastEmojiSentAt;
  late bool _isFreeCall = widget.isFreeCall;
  late int _freeCallSeconds = widget.isFreeCall
      ? FreeCallRepository.callSeconds
      : 0;

  /// End is ignored for [_endGuard] after the screen opens.
  static const Duration _endGuard = Duration(milliseconds: 800);
  bool _endArmed = false;
  Timer? _endGuardTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _endGuardTimer = Timer(_endGuard, () => _endArmed = true);

    _agoraEngine = widget.agoraEngine ?? context.read<RealCallEngine>();
    _agoraEvents = _agoraEngine.events.listen(_onAgoraEvent);
    _repository = context.read<DiscoverRepository>();
    _calls = context.read<RealCallRepository>();
    _callSocketEvents = _calls.events.listen(_onCallSocketEvent);
    _publisherTimer = Timer(widget.publisherTimeout, () {
      _onStreamError('no publisher joined');
    });
    // A free call's seconds count from the moment the video plays.
    if (!_isFreeCall) _startMaxDurationTimer();
    _connectToAgora();
    _setUpCamera();
    unawaited(_loadEmojis());
  }

  Future<void> _loadEmojis() async {
    try {
      final list = await _repository.getCallEmojis();
      if (!mounted || _closed || list.isEmpty) return;
      setState(() => _emojis = list);
    } catch (_) {
      // Optional enhancement: missing/failed fetch keeps emoji button hidden.
    }
  }

  void _toggleEmojiPicker() {
    if (_emojis.isEmpty) return;
    final next = !_emojiPickerOpen;
    setState(() => _emojiPickerOpen = next);
    if (next) {
      _resetEmojiAutoHide();
    } else {
      _emojiAutoHideTimer?.cancel();
    }
  }

  void _resetEmojiAutoHide() {
    _emojiAutoHideTimer?.cancel();
    _emojiAutoHideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_closed && _emojiPickerOpen) {
        setState(() => _emojiPickerOpen = false);
      }
    });
  }

  void _onEmojiSelected(CallEmoji item) {
    if (_closed || _ended || !_playbackStarted) return;
    final id = _callId;
    if (id == null) return;
    final now = DateTime.now();
    final last = _lastEmojiSentAt;
    if (last != null &&
        now.difference(last) < const Duration(milliseconds: 300)) {
      return;
    }
    _lastEmojiSentAt = now;
    _resetEmojiAutoHide();
    _emojiController.spawn(item.emoji);
    AnalyticsService.instance.buttonTap('video_call_emoji_send');
    unawaited(
      _calls.sendCallEmoji(callId: id, emojiId: item.id, emoji: item.emoji),
    );
  }

  /// Gets this call's token (unless already provided via [widget.initialToken])
  /// and joins its channel as a viewer.
  Future<void> _connectToAgora() async {
    final userId = context.read<TokenManager>().userId ?? '';
    final partnerId = widget.profile.id;
    try {
      final token =
          widget.initialToken ??
          await _repository.getCallToken(
            partnerId,
            initiatedBy: widget.initiatedBy,
          );
      // The screen closed while waiting: end the started call cleanly.
      if (_closed || _ended) {
        final tokenCallId = token.callId;
        if (tokenCallId != null && !_endedByServer && !_endSent) {
          _endSent = true;
          unawaited(_calls.endCall(tokenCallId).catchError((_) => null));
        }
        return _stopPublisher(token.callId, reason: 'connectToAgora _closed');
      }
      _callId = token.callId;
      _publisherUid = token.publisherUid;
      _intervalSeconds = token.intervalSeconds;
      if (token.showTimer != null) _serverShowTimer = token.showTimer;
      if (token.diamondBalance != null) _diamondBalance = token.diamondBalance;
      if (token.lowDiamondThreshold != null && token.lowDiamondThreshold! > 0) {
        _lowDiamondThreshold = token.lowDiamondThreshold!;
      }
      if (mounted) setState(() {});
      ChatLog.fakeCall(
        'agora-token parsed callId=${token.callId} channel=${token.channel} '
        'uid=${token.uid} isDirectVideo=${token.isDirectVideo} '
        'usesDirectVideo=${token.usesDirectVideo} '
        'videoUrl=${token.videoUrl ?? '(null)'} '
        'allVideosWatched=${token.allVideosWatched}',
        partnerId: partnerId,
        channel: token.channel,
      );
      if (token.allVideosWatched) {
        widget.onAllVideosWatched?.call();
      }
      if (token.isFreeTrial && !_isFreeCall) {
        _activateFreeTrial(token.freeCallSeconds);
      }
      if (_videoDone) return;

      final agoraUid = token.uid ?? agoraUidFromId(userId);
      if (token.usesDirectVideo) {
        _isDirectVideo = true;
        // Never wait for Agora remote UID 999999 in Direct Video mode.
        _publisherTimer?.cancel();
        _publisherTimer = null;
        final videoUrl = token.videoUrl;
        if (videoUrl == null || videoUrl.isEmpty) {
          _onStreamError('missing videoUrl');
          return;
        }
        ChatLog.fakeCall(
          'direct video mode: playing videoUrl and joining Agora in background',
          partnerId: partnerId,
          channel: token.channel,
        );
        unawaited(_startDirectVideo(videoUrl));
        if (_agoraEngine is DirectVideoCallEngine) {
          await (_agoraEngine as DirectVideoCallEngine).joinDirectVideo(
            channel: token.channel,
            token: token.token,
            uid: agoraUid,
          );
        } else {
          await _agoraEngine.joinAsViewer(
            channel: token.channel,
            token: token.token,
            uid: agoraUid,
          );
          await _agoraEngine.setRemoteAudioMuted(true);
        }
        return;
      }

      ChatLog.fakeCall(
        'joining as viewer',
        partnerId: partnerId,
        channel: token.channel,
      );
      await _agoraEngine.joinAsViewer(
        channel: token.channel,
        token: token.token,
        uid: agoraUid,
      );
    } catch (e, stack) {
      ChatLog.failure('video call stream failed', e, stack);
      if (e is ApiException && e.statusCode == 402) {
        if (_closed || _videoDone || _ended) return;
        _ended = true;
        _videoDone = true;
        _publisherTimer?.cancel();
        _maxDurationTimer?.cancel();
        (widget.onInsufficientDiamonds ?? widget.onPlaybackFailed)();
        return;
      }
      final lower = e is ApiException ? e.message.toLowerCase() : '';
      final isNoVideos =
          e is ApiException &&
          (lower.contains('no unwatched videos') ||
              (e.statusCode == 404 && !lower.contains('not found')));
      if (isNoVideos && widget.onNoUnwatchedVideos != null) {
        if (_closed || _videoDone) return;
        _videoDone = true;
        _publisherTimer?.cancel();
        widget.onNoUnwatchedVideos!();
        return;
      }
      if (e is ApiException &&
          e.statusCode == 404 &&
          lower.contains('not found')) {
        widget.onAllVideosWatched?.call();
      }
      final userMessage =
          e is ApiException &&
              (e.statusCode == 403 ||
                  e.statusCode == 404 ||
                  e.statusCode == 409) &&
              e.message.trim().isNotEmpty
          ? e.message.trim()
          : null;
      _onStreamError('$e', userMessage: userMessage);
    }
  }

  static const MethodChannel _audioChannel = MethodChannel(
    'com.crushcall.realvideo/audio',
  );

  Future<void> _prepareDirectAudioFocus() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _audioChannel.invokeMethod<bool>('prepareMediaPlayback', {
        'speakerOn': _speakerOn,
      });
    } catch (_) {}
  }

  Future<void> _releaseDirectAudioFocus() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _audioChannel.invokeMethod<void>('releaseMediaPlayback');
    } catch (_) {}
  }

  Future<void> _startDirectVideo(String url) async {
    ChatLog.fakeCall(
      'video_player initializing url=$url',
      partnerId: widget.profile.id,
    );
    final player =
        widget.directVideoPlayerFactory?.call(url) ??
        _NetworkDirectVideoPlayer(url);
    _directVideoPlayer = player;
    _directVideoDisposed = false;
    try {
      unawaited(_prepareDirectAudioFocus());
      await player.initialize();
      ChatLog.fakeCall(
        'video_player initialized hasError=${player.hasError} '
        'errorDescription=${player.errorDescription}',
        partnerId: widget.profile.id,
      );
      if (_closed || _videoDone || _ended || !mounted) {
        await _disposeDirectVideoPlayer(player);
        return;
      }
      if (player.hasError) {
        _onStreamError(player.errorDescription ?? 'direct video error');
        return;
      }
      final targetVolume = _speakerOn ? 1.0 : 0.0;
      await player.setLooping(true);
      await player.setVolume(targetVolume);
      if (_closed || _videoDone || _ended || !mounted) {
        await _disposeDirectVideoPlayer(player);
        return;
      }
      player.addListener(_onDirectVideoTick);
      await player.play();
      // Re-apply volume if platform reset gain on play() start.
      if (player.volume != targetVolume) {
        await player.setVolume(targetVolume);
      }
      if (_closed || _videoDone || _ended || !mounted) {
        await _disposeDirectVideoPlayer(player);
        return;
      }
      if (_playbackStarted) return;
      _playbackStarted = true;
      ChatLog.fakeCall(
        'direct video started vol=${player.volume} isPlaying=${player.isPlaying}',
        partnerId: widget.profile.id,
      );
      _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
        if (mounted) setState(() => _elapsed = t.tick);
      });
      if (_isFreeCall) _startMaxDurationTimer();
      setState(
        () => _partnerView = KeyedSubtree(
          key: const ValueKey('video-call-partner-direct-view'),
          child: player.buildView(),
        ),
      );
      widget.onPlaybackStarted();
    } catch (e, stack) {
      ChatLog.fakeCall(
        'video_player init/play ERROR: $e errorDescription=${player.errorDescription}',
        partnerId: widget.profile.id,
      );
      ChatLog.failure('direct video playback failed', e, stack);
      await _disposeDirectVideoPlayer(player);
      _onStreamError('$e');
    }
  }

  /// Seamlessly swaps the playing direct video when `call:next_video` arrives
  /// at a minute boundary, keeping the Agora session and audio focus alive.
  Future<void> _swapDirectVideo(String url) async {
    if (_closed || _videoDone || _ended || !mounted) return;
    final seq = ++_nextVideoSeq;
    ChatLog.fakeCall(
      'call:next_video initializing url=$url seq=$seq',
      partnerId: widget.profile.id,
      channel: _callId,
    );
    final newPlayer =
        widget.directVideoPlayerFactory?.call(url) ??
        _NetworkDirectVideoPlayer(url);
    try {
      await newPlayer.initialize();
      if (_closed ||
          _videoDone ||
          _ended ||
          !mounted ||
          seq != _nextVideoSeq ||
          newPlayer.hasError) {
        if (newPlayer.hasError) {
          ChatLog.fakeCall(
            'call:next_video init error: ${newPlayer.errorDescription}',
            partnerId: widget.profile.id,
            channel: _callId,
          );
        }
        await _disposePlayerOnly(newPlayer);
        return;
      }
      final targetVolume = _speakerOn ? 1.0 : 0.0;
      await newPlayer.setLooping(true);
      await newPlayer.setVolume(targetVolume);
      if (_closed || _videoDone || _ended || !mounted || seq != _nextVideoSeq) {
        await _disposePlayerOnly(newPlayer);
        return;
      }
      newPlayer.addListener(_onDirectVideoTick);
      await newPlayer.play();
      if (newPlayer.volume != targetVolume) {
        await newPlayer.setVolume(targetVolume);
      }
      if (_closed || _videoDone || _ended || !mounted || seq != _nextVideoSeq) {
        await _disposePlayerOnly(newPlayer);
        return;
      }
      final oldPlayer = _directVideoPlayer;
      _directVideoPlayer = newPlayer;
      _directVideoDisposed = false;
      _isDirectVideo = true;
      setState(
        () => _partnerView = KeyedSubtree(
          key: ValueKey('video-call-partner-direct-view-$seq'),
          child: newPlayer.buildView(),
        ),
      );
      if (oldPlayer != null && oldPlayer != newPlayer) {
        await _disposePlayerOnly(oldPlayer);
      }
      ChatLog.fakeCall(
        'call:next_video swapped successfully seq=$seq',
        partnerId: widget.profile.id,
        channel: _callId,
      );
    } catch (e, stack) {
      ChatLog.failure('call:next_video failed', e, stack);
      await _disposePlayerOnly(newPlayer);
    }
  }

  Future<void> _disposePlayerOnly(DirectVideoPlayer player) async {
    player.removeListener(_onDirectVideoTick);
    try {
      await player.setVolume(0.0);
    } catch (_) {}
    try {
      await player.pause();
    } catch (_) {}
    try {
      await player.dispose();
    } catch (_) {}
  }

  void _onDirectVideoTick() {
    final player = _directVideoPlayer;
    if (player == null || _closed || _videoDone || _ended) return;
    if (player.hasError) {
      _onStreamError(player.errorDescription ?? 'direct video playback error');
    }
  }

  Future<void> _disposeDirectVideoPlayer([DirectVideoPlayer? target]) async {
    final player = target ?? _directVideoPlayer;
    if (player == null) return;
    if (_directVideoPlayer == player) {
      _directVideoPlayer = null;
      if (_directVideoDisposed) return;
      _directVideoDisposed = true;
    } else if (_directVideoDisposed) {
      return;
    }
    player.removeListener(_onDirectVideoTick);
    try {
      await player.setVolume(0.0);
    } catch (_) {}
    try {
      await player.pause();
    } catch (_) {}
    try {
      await player.dispose();
    } catch (_) {}
    unawaited(_releaseDirectAudioFocus());
  }

  void _onCallSocketEvent(CallSocketEvent event) {
    if (_closed || _videoDone || _ended) return;
    final id = _callId;
    final eventCallId = event.callId.trim();
    if (event.name == 'call:ended') {
      if (id != null && eventCallId.isNotEmpty && eventCallId != id.trim()) {
        return;
      }
    } else if (id == null || eventCallId != id.trim()) {
      return;
    }
    switch (event.name) {
      case 'call:ended':
        final reason = '${event.data['reason'] ?? ''}';
        final rawSeconds = event.data['durationSeconds'];
        final seconds = rawSeconds is num ? rawSeconds.toInt() : _elapsed;
        final endedBalance = readDiamondBalance(event.data);
        if (endedBalance != null) {
          widget.onDiamondBalanceUpdated?.call(endedBalance);
        }
        ChatLog.fakeCall(
          'call:ended reason=$reason durationSeconds=$seconds'
          '${endedBalance != null ? ' diamondBalance=$endedBalance' : ''}',
          partnerId: widget.profile.id,
        );
        if (_isFreeCall && reason == 'out_of_diamonds') {
          _markFreeCallUsedSafely();
        }
        if (reason == 'no_videos' || event.data['allVideosWatched'] == true) {
          widget.onAllVideosWatched?.call();
        }
        _ended = true;
        _endedByServer = true;
        _videoDone = true;
        _maxDurationTimer?.cancel();
        _maxDurationTimer = null;
        _backgroundEndTimer?.cancel();
        _backgroundEndTimer = null;
        _publisherTimer?.cancel();
        _ticker?.cancel();
        if (_continueDialogOpen) {
          _continueCancelSignal?.value = true;
        }
        if (_lowDiamondDialogOpen) {
          _lowDiamondCancelSignal?.value = true;
        }
        unawaited(_disposeDirectVideoPlayer());
        if (_partnerView != null && mounted) {
          setState(() => _partnerView = null);
        }
        unawaited(_agoraEngine.leaveViewer());
        if (widget.onServerEnded != null) {
          widget.onServerEnded!(reason, seconds);
        } else {
          widget.onEnd();
        }
      case 'call:free_trial_started':
        final rawFree = event.data['freeCallSeconds'];
        final freeSeconds = rawFree is num
            ? rawFree.toInt()
            : (int.tryParse('$rawFree') ?? 0);
        _markFreeCallUsedSafely();
        _activateFreeTrial(freeSeconds);
      case 'call:next_video':
        if (event.data['allVideosWatched'] == true) {
          widget.onAllVideosWatched?.call();
        }
        final rawUrl = event.data['videoUrl'];
        if (rawUrl is String && rawUrl.trim().isNotEmpty) {
          unawaited(_swapDirectVideo(ApiConfig.resolveUrl(rawUrl)));
        }
      case 'call:diamonds_deducted':
        if (_isFreeCall) break;
        final rawShowTimer = event.data['showTimer'];
        if (rawShowTimer is bool) _serverShowTimer = rawShowTimer;
        final rawThreshold = event.data['lowDiamondThreshold'];
        if (rawThreshold is num && rawThreshold.toInt() > 0) {
          _lowDiamondThreshold = rawThreshold.toInt();
        }
        final balance = readDiamondBalance(event.data);
        if (balance != null) {
          _diamondBalance = balance;
          widget.onDiamondBalanceUpdated?.call(balance);
        }
        if (mounted) setState(() {});
      case 'call:low_diamonds':
        if (_isFreeCall) break;
        final rawRequired = event.data['requiredDiamonds'];
        final parsedRequired = rawRequired is num
            ? rawRequired.toInt()
            : _lowDiamondThreshold;
        if (parsedRequired > 0) _lowDiamondThreshold = parsedRequired;
        final parsedBalance = readDiamondBalance(event.data);
        if (parsedBalance != null) {
          _diamondBalance = parsedBalance;
          if (parsedBalance <= 100) {
            _serverShowTimer = true;
          }
          widget.onDiamondBalanceUpdated?.call(parsedBalance);
        }
        if (mounted) setState(() {});
      case 'call:emoji':
        final reaction = CallEmojiReaction.fromPayload(event.data);
        if (reaction == null) break;
        if (reaction.senderRole == 'user') break;
        _emojiController.spawn(reaction.emoji, fromPartner: true);
    }
  }

  /// Tells the backend the call is over. Nothing waits for it and its failure
  /// changes nothing here.
  void _stopPublisher(String? callId, {String reason = 'unspecified'}) {
    if (_publisherStopped) return;
    if (callId == null) {
      ChatLog.fakeCall(
        'no callId in the token response: publisher not stopped',
      );
      return;
    }
    _publisherStopped = true;
    ChatLog.fakeCall(
      'calling stopPublisher callId=$callId reason=$reason',
      partnerId: widget.profile.id,
      channel: _callId,
    );
    unawaited(
      _repository.stopPublisher(callId).catchError((Object e) {
        ChatLog.fakeCall('publisher stop failed: $e');
      }),
    );
  }

  /// Anyone else in the channel is ignored.
  bool _isPublisher(int uid) => _publisherUid == null || uid == _publisherUid;

  void _onAgoraEvent(RealCallEngineEvent event) {
    if (_closed || _videoDone) return;
    switch (event) {
      case RealCallJoined():
        _joinedChannel = true;
        if (_isDirectVideo) {
          // Ensure direct-video playback volume and Android media audio focus
          // remain active after Agora finishes joining.
          unawaited(_prepareDirectAudioFocus());
          unawaited(_directVideoPlayer?.setVolume(_speakerOn ? 1.0 : 0.0));
          if (_agoraEngine is! DirectVideoCallEngine) {
            unawaited(_agoraEngine.setRemoteAudioMuted(true));
          }
          ChatLog.fakeCall(
            'Agora joined in direct-video mode (video_player vol=${_directVideoPlayer?.volume}, speakerOn=$_speakerOn)',
            partnerId: widget.profile.id,
            channel: _callId,
          );
        } else {
          // Keep speaker preference synced once viewer channel join completes.
          unawaited(_agoraEngine.setRemoteAudioMuted(!_speakerOn));
        }
        // The server starts billing on this.
        final callId = _callId;
        if (callId != null) {
          unawaited(
            _calls.emitJoined(callId, intervalSeconds: _intervalSeconds),
          );
        }
      case RealCallRemoteJoined(:final uid):
        if (!_isDirectVideo && _isPublisher(uid)) _onPublisherJoined(uid);
      case RealCallRemoteLeft(:final uid):
        // The publisher leaves when the video is over (legacy mode only).
        if (!_isDirectVideo && _playbackStarted && _isPublisher(uid)) {
          _endCallOnce(sendCallEnd: false, leaveNow: false);
        }
      case RealCallEngineFailed(:final message):
        _onStreamError(message);
    }
  }

  void _onPublisherJoined(int uid) {
    if (_playbackStarted) return;
    _publisherTimer?.cancel();
    _playbackStarted = true;
    ChatLog.fakeCall('publisher joined uid=$uid', partnerId: widget.profile.id);
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (mounted) setState(() => _elapsed = t.tick);
    });
    if (_isFreeCall) _startMaxDurationTimer();
    // Built once: a new view on every timer tick would reset the video.
    setState(
      () => _partnerView = KeyedSubtree(
        key: const ValueKey('video-call-partner-agora-view'),
        child: _agoraEngine.remoteView(uid),
      ),
    );
    widget.onPlaybackStarted();
  }

  /// Before the stream started: there is no video to show. Later: the call
  /// drops.
  void _onStreamError(String reason, {String? userMessage}) {
    if (_closed || _videoDone || _ended) return;
    _ended = true;
    _videoDone = true;
    _maxDurationTimer?.cancel();
    _maxDurationTimer = null;
    _backgroundEndTimer?.cancel();
    _backgroundEndTimer = null;
    _continueCancelSignal?.dispose();
    _continueCancelSignal = null;
    _lowDiamondCancelSignal?.dispose();
    _lowDiamondCancelSignal = null;
    _publisherTimer?.cancel();
    _ticker?.cancel();
    unawaited(_disposeDirectVideoPlayer());
    unawaited(_agoraEngine.leaveViewer());
    final callId = _callId;
    if (callId != null &&
        !_endedByServer &&
        !_endSent &&
        (_joinedChannel || _isDirectVideo)) {
      _endSent = true;
      unawaited(_calls.endCall(callId).catchError((_) => null));
    }
    ChatLog.fakeCall('stream failed: $reason', partnerId: widget.profile.id);
    if (_playbackStarted) {
      widget.onEnd();
    } else if (userMessage != null && widget.onPlaybackError != null) {
      widget.onPlaybackError!(userMessage);
    } else {
      widget.onPlaybackFailed();
    }
  }

  /// Strict active call limit reached (59 s for automatic incoming recorded
  /// calls): stops remote video, disconnects Agora, notifies server once, and
  /// closes the call.
  void _markFreeCallUsedSafely() {
    if (!mounted) return;
    try {
      final repo = context.read<FreeCallRepository>();
      String? userId;
      try {
        userId = context.read<TokenManager>().userId;
      } catch (_) {}
      unawaited(repo.markFreeCallUsed(userId: userId));
    } catch (_) {}
  }

  bool get _showTimer {
    if (_isFreeCall) return true;
    if (_serverShowTimer != null) return _serverShowTimer!;
    int? effectiveBalance = _diamondBalance;
    if (effectiveBalance == null && mounted) {
      try {
        effectiveBalance = context.read<DiamondBloc>().state.balance;
      } catch (_) {}
    }
    if (effectiveBalance != null) {
      return effectiveBalance <= 100;
    }
    return true;
  }

  /// The server made this a free call of [serverSeconds] (0: not said).
  void _activateFreeTrial(int serverSeconds) {
    final wasFree = _isFreeCall;
    _isFreeCall = true;
    _freeCallSeconds = serverSeconds > 0
        ? math.min(serverSeconds, FreeCallRepository.callSeconds)
        : FreeCallRepository.callSeconds;
    if (!wasFree && !_closed && !_ended) {
      _maxDurationTimer?.cancel();
      // Not playing yet: the timer starts with the video.
      if (_playbackStarted) {
        _maxDurationTimer = Timer(
          Duration(seconds: math.max(0, _freeCallSeconds - _elapsed)),
          _onMaxDurationReached,
        );
      }
    }
    if (mounted) setState(() {});
  }

  void _startMaxDurationTimer() {
    _maxDurationTimer?.cancel();
    _maxDurationTimer = null;
    final maxDuration = _isFreeCall && _freeCallSeconds > 0
        ? (_freeCallSeconds >= 2
              ? Duration(milliseconds: _freeCallSeconds * 1000 - 500)
              : Duration(seconds: _freeCallSeconds))
        : widget.maxCallDuration;
    if (maxDuration != null && !_closed && !_ended) {
      _maxDurationTimer = Timer(maxDuration, _onMaxDurationReached);
    }
  }

  void _onMaxDurationReached() {
    if (_closed || _ended) return;
    if (_isFreeCall) {
      ChatLog.fakeCall(
        'max free call duration ($_freeCallSeconds s) reached',
        partnerId: widget.profile.id,
      );
      _endCallOnce(
        sendCallEnd: true,
        leaveNow: true,
        then: widget.onFreeTimeOver,
      );
      return;
    }
    if (_continueDialogOpen) return;
    ChatLog.fakeCall(
      'max call duration (${widget.maxCallDuration?.inSeconds}s) reached — '
      'showing continue call dialog',
      partnerId: widget.profile.id,
    );
    unawaited(_promptContinueCall());
  }

  Future<void> _promptContinueCall() async {
    if (_closed ||
        _ended ||
        _endedByServer ||
        _continueDialogOpen ||
        !mounted) {
      return;
    }
    _continueDialogOpen = true;
    _continueCancelSignal?.dispose();
    final cancelSignal = ValueNotifier<bool>(false);
    _continueCancelSignal = cancelSignal;

    ContinueCallOutcome outcome = ContinueCallOutcome.ended;
    try {
      outcome = await showContinueCallDialog(
        context,
        partnerId: widget.profile.id,
        timeout: widget.continuePromptTimeout,
        cancelSignal: cancelSignal,
        openPurchaseDialog: widget.openPurchaseDialog,
        onDiamondBalanceUpdated: (balance) {
          widget.onDiamondBalanceUpdated?.call(balance);
          if (!mounted) return;
          try {
            final diamonds = context.read<DiamondBloc>();
            if (!diamonds.isClosed) {
              diamonds.add(DiamondBalanceUpdated(balance));
            }
          } catch (_) {}
        },
      );
    } finally {
      _continueDialogOpen = false;
      if (_continueCancelSignal == cancelSignal) {
        _continueCancelSignal = null;
      }
      cancelSignal.dispose();
    }

    if (_closed || _ended || _endedByServer || !mounted) return;
    if (outcome == ContinueCallOutcome.continued) {
      ChatLog.fakeCall(
        'user chose Continue Call — restarting timer',
        partnerId: widget.profile.id,
      );
      _startMaxDurationTimer();
      return;
    }
    _endCallOnce(sendCallEnd: true, leaveNow: true);
  }

  /// [then] is told instead of [VideoCallScreen.onEnd], when given.
  void _endCallOnce({
    required bool sendCallEnd,
    required bool leaveNow,
    VoidCallback? then,
  }) {
    if (_closed || _ended) return;
    _ended = true;
    _videoDone = true;
    _maxDurationTimer?.cancel();
    _maxDurationTimer = null;
    _backgroundEndTimer?.cancel();
    _backgroundEndTimer = null;
    _continueCancelSignal?.dispose();
    _continueCancelSignal = null;
    _lowDiamondCancelSignal?.dispose();
    _lowDiamondCancelSignal = null;
    _publisherTimer?.cancel();
    _ticker?.cancel();
    _endGuardTimer?.cancel();
    unawaited(_disposeDirectVideoPlayer());
    if (leaveNow) {
      if (_partnerView != null && mounted) {
        setState(() => _partnerView = null);
      }
      unawaited(_agoraEngine.leaveViewer());
    }
    final callId = _callId;
    if (sendCallEnd && callId != null && !_endedByServer && !_endSent) {
      _endSent = true;
      unawaited(_endCallAndSync(callId));
    }
    if (leaveNow && callId != null && !_endedByServer) {
      _stopPublisher(callId, reason: 'endCallOnce(leaveNow)');
    }
    (then ?? widget.onEnd)();
  }

  Future<void> _endCallAndSync(String callId) async {
    DiamondRepository? diamondRepo;
    if (mounted) {
      try {
        diamondRepo = context.read<DiamondRepository>();
      } catch (_) {}
    }
    try {
      final balance = await _calls.endCall(callId);
      if (balance != null) {
        widget.onDiamondBalanceUpdated?.call(balance);
        diamondRepo?.publishBalance(balance);
      }
    } catch (_) {}
    if (diamondRepo != null) {
      try {
        await diamondRepo.getBalance();
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------- camera

  Future<void> _setUpCamera() async {
    final permissions = context.read<PermissionRepository>();
    _requestingPermissions = true;
    PermissionResult camera;
    PermissionResult mic;
    try {
      camera = await permissions.request(AppPermission.camera);
      mic = await permissions.request(AppPermission.microphone);
    } finally {
      _requestingPermissions = false;
      _lastPermissionEndedAt = DateTime.now();
    }
    if (!mounted || _closed) return;
    setState(() {
      _cameraAllowed = camera == PermissionResult.granted;
      _micAllowed = mic == PermissionResult.granted;
    });
    // The call starts unmuted when the microphone is allowed.
    if (_micAllowed) await _setMuted(false);
    if (!mounted || _closed || !_cameraAllowed) return;
    try {
      _cameras = await availableCameras();
    } catch (_) {
      _cameras = const [];
    }
    if (!mounted || _closed) return;
    if (_cameras.isEmpty) {
      setState(() => _cameraUnavailable = true);
      return;
    }
    final front = _cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => _cameras.first,
    );
    await _openCamera(front);
  }

  Future<void> _openCamera(CameraDescription description) async {
    final controller = CameraController(
      description,
      ResolutionPreset.medium,
      enableAudio: false,
    );
    try {
      await controller.initialize();
    } catch (_) {
      await controller.dispose();
      if (mounted) setState(() => _cameraUnavailable = true);
      return;
    }
    if (!mounted || _closed) {
      await controller.dispose();
      return;
    }
    setState(() {
      _camera = controller;
      _lastCameraDescription = description;
      _cameraUnavailable = false;
    });
  }

  Future<void> _toggleCamera() async {
    if (_switchingCamera || !_cameraAllowed || _cameraUnavailable) return;
    _switchingCamera = true;
    final turningOff = !_cameraOff;
    AnalyticsService.instance.buttonTap(
      turningOff ? 'video_call_camera_off' : 'video_call_camera_on',
    );
    if (turningOff) {
      final current = _camera;
      setState(() {
        _cameraOff = true;
        _camera = null;
      });
      await current?.dispose();
    } else {
      setState(() => _cameraOff = false);
      final target =
          _lastCameraDescription ??
          (_cameras.isNotEmpty
              ? _cameras.firstWhere(
                  (c) => c.lensDirection == CameraLensDirection.front,
                  orElse: () => _cameras.first,
                )
              : null);
      if (target != null && mounted && !_closed) {
        await _openCamera(target);
      }
    }
    _switchingCamera = false;
  }

  Future<void> _flipCamera() async {
    final current = _camera;
    if (current == null || _switchingCamera || _cameras.length < 2) return;
    AnalyticsService.instance.buttonTap('video_call_camera_flip');
    _switchingCamera = true;
    final direction = current.description.lensDirection;
    final next = _cameras.firstWhere(
      (c) => c.lensDirection != direction,
      orElse: () => current.description,
    );
    if (next != current.description) {
      // Most phones cannot keep two cameras open: close this one first,
      // then open the other side.
      setState(() => _camera = null);
      await current.dispose();
      if (mounted && !_closed) await _openCamera(next);
    }
    _switchingCamera = false;
  }

  bool get _recentlyRequestedPermission {
    final last = _lastPermissionEndedAt;
    if (last == null) return false;
    return DateTime.now().difference(last) < const Duration(seconds: 2);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      _backgroundEndTimer?.cancel();
      _backgroundEndTimer = null;
      if (!_ended && !_closed) {
        ChatLog.fakeCall(
          'app detached — auto-ending video call',
          partnerId: widget.profile.id,
          channel: _callId,
        );
        _endCallOnce(sendCallEnd: true, leaveNow: true);
      }
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _backgroundEndTimer?.cancel();
      _backgroundEndTimer = null;
    } else if (state == AppLifecycleState.paused) {
      if (!_requestingPermissions &&
          !_recentlyRequestedPermission &&
          !RazorpayPaymentCheckout.isCheckoutOpen &&
          !_ended &&
          !_closed) {
        _backgroundEndTimer?.cancel();
        _backgroundEndTimer = Timer(const Duration(milliseconds: 600), () {
          if (_closed ||
              _ended ||
              _requestingPermissions ||
              _recentlyRequestedPermission ||
              RazorpayPaymentCheckout.isCheckoutOpen) {
            return;
          }
          if (WidgetsBinding.instance.lifecycleState !=
              AppLifecycleState.paused) {
            return;
          }
          ChatLog.fakeCall(
            'app backgrounded (paused > 600ms) — auto-ending video call',
            partnerId: widget.profile.id,
            channel: _callId,
          );
          _endCallOnce(sendCallEnd: true, leaveNow: true);
        });
      }
    }
    // The camera must be released while the app is temporarily paused
    // (e.g. permission dialog / Razorpay checkout / inactive overlay).
    final camera = _camera;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (camera != null) {
        _camera = null;
        camera.dispose();
        if (mounted) setState(() {});
        _resumeWith = camera.description;
      }
    } else if (state == AppLifecycleState.resumed) {
      final description = _resumeWith;
      _resumeWith = null;
      if (description != null && !_closed) _openCamera(description);
    }
  }

  CameraDescription? _resumeWith;

  bool _micBusy = false;

  /// Unmute opens the real microphone, mute closes it.
  Future<void> _setMuted(bool muted) async {
    if (_micBusy) return;
    _micBusy = true;
    try {
      if (muted) {
        await _mic.stop();
        unawaited(_agoraEngine.setMuted(true));
        if (mounted) setState(() => _muted = true);
        return;
      }
      if (!_micAllowed) {
        _requestingPermissions = true;
        try {
          final result = await context.read<PermissionRepository>().request(
            AppPermission.microphone,
          );
          _micAllowed = result == PermissionResult.granted;
        } finally {
          _requestingPermissions = false;
          _lastPermissionEndedAt = DateTime.now();
        }
      }
      final opened = _micAllowed && !_closed && await _mic.start();
      unawaited(_agoraEngine.setMuted(!opened));
      if (!mounted) return;
      setState(() => _muted = !opened);
      if (!opened) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(AppStrings.callMicUnavailable),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
      }
    } finally {
      _micBusy = false;
    }
  }

  void _toggleMute() {
    AnalyticsService.instance.buttonTap('video_call_mute_toggle');
    _setMuted(!_muted);
  }

  /// Hang up now.
  void _onEndPressed() {
    // Ignore the tap that opened the call carrying over onto End.
    if (_closed || !_endArmed || _ended) return;
    AnalyticsService.instance.buttonTap('video_call_end');
    ChatLog.fakeCall('End pressed', partnerId: widget.profile.id);
    _endCallOnce(sendCallEnd: true, leaveNow: false);
  }

  @override
  void dispose() {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _endGuardTimer?.cancel();
    _maxDurationTimer?.cancel();
    _maxDurationTimer = null;
    _backgroundEndTimer?.cancel();
    _backgroundEndTimer = null;
    _continueCancelSignal?.dispose();
    _continueCancelSignal = null;
    _lowDiamondCancelSignal?.dispose();
    _lowDiamondCancelSignal = null;
    _publisherTimer?.cancel();
    _emojiAutoHideTimer?.cancel();
    _emojiController.dispose();
    _agoraEvents?.cancel();
    _callSocketEvents?.cancel();
    unawaited(_disposeDirectVideoPlayer());
    _agoraEngine.leaveViewer();
    if (_callId != null && !_endedByServer) {
      _stopPublisher(
        _callId,
        reason:
            'dispose(ended=$_ended videoDone=$_videoDone playbackStarted=$_playbackStarted)',
      );
    }
    final camera = _camera;
    _camera = null;
    camera?.dispose();
    // Releases the microphone (only if this screen created it).
    if (widget.microphone == null) {
      _mic.dispose();
    } else {
      _mic.stop();
    }

    super.dispose();
  }

  // -------------------------------------------------------------------- UI

  static String _format(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    return PopScope(
      canPop: false,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          key: const ValueKey('video-call'),
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              _PartnerVideo(profile: profile, view: _partnerView),
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x991A082C),
                        Color(0x001A082C),
                        Color(0x001A082C),
                        Color(0xCC1A082C),
                      ],
                      stops: [0, 0.25, 0.65, 1],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: FloatingEmojiOverlay(controller: _emojiController),
              ),
              SafeArea(
                child: Column(
                  children: [
                    _CallHeader(
                      profile: profile,
                      time: _format(_elapsed),
                      showTimer: _showTimer,
                      recorded: widget.initiatedBy == CallerRole.partner,
                    ),
                    const Spacer(),
                    if (_playbackStarted &&
                        _emojiPickerOpen &&
                        _emojis.isNotEmpty)
                      CallEmojiPickerBar(
                        emojis: _emojis,
                        onSelected: _onEmojiSelected,
                      ),
                    _CallControls(
                      muted: _muted,
                      cameraOff: _cameraOff,
                      canToggleCamera: _cameraAllowed && !_cameraUnavailable,
                      canFlip: !_cameraOff && _camera != null && _cameras.length > 1,
                      showEmoji: _playbackStarted && _emojis.isNotEmpty,
                      emojiOpen: _emojiPickerOpen,
                      onEmojiToggle: _toggleEmojiPicker,
                      onMute: _toggleMute,
                      onCameraToggle: _toggleCamera,
                      onFlip: _flipCamera,
                      onEnd: _onEndPressed,
                    ),
                  ],
                ),
              ),
              _SelfPreview(
                camera: _camera,
                showCameraOff: _cameraOff || !_cameraAllowed || _cameraUnavailable,
                muted: _muted,
                micLevel: _mic.level,
                onTap: _cameraAllowed && !_cameraUnavailable
                    ? _toggleCamera
                    : null,
              ),
              if (profile.id.isNotEmpty)
                Positioned(
                  top:
                      MediaQuery.paddingOf(context).top +
                      AppDimensions.md +
                      156 +
                      AppDimensions.sm,
                  right: AppDimensions.lg,
                  child: GestureDetector(
                    key: const ValueKey('video-call-more'),
                    onTap: () async {
                      SafetyRepository? safety;
                      try {
                        safety = context.read<SafetyRepository>();
                      } catch (_) {}
                      final wasBlocked =
                          safety?.isPartnerBlocked(profile.id) ?? false;
                      await showPartnerSafetySheet(
                        context,
                        partnerId: profile.id,
                        partnerName: profile.name,
                        isBlocked: wasBlocked,
                      );
                      final nowBlocked =
                          safety?.isPartnerBlocked(profile.id) ?? false;
                      if (!wasBlocked && nowBlocked && mounted && !_closed) {
                        _onEndPressed();
                      }
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: Glass.onPhoto(),
                      child: const Icon(
                        Icons.more_vert_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The publisher's video; their blurred photo until it arrives.
class _PartnerVideo extends StatelessWidget {
  const _PartnerVideo({required this.profile, required this.view});

  final ProfileModel profile;
  final Widget? view;

  @override
  Widget build(BuildContext context) {
    final video = view;
    if (video != null) return video;
    final photoUrl = profile.avatarImageUrl;
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;
    return Stack(
      fit: StackFit.expand,
      children: [
        RingBackdrop(photoUrl: photoUrl),
        Align(
          alignment: hasPhoto ? Alignment.bottomCenter : Alignment.center,
          child: Padding(
            padding: hasPhoto
                ? const EdgeInsets.only(bottom: 140)
                : EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!hasPhoto) RingAvatar(url: photoUrl, size: 132),
                const SizedBox(
                  key: ValueKey('video-call-connecting'),
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: AppDimensions.md),
                Text(
                  AppStrings.videoCallConnecting,
                  key: const ValueKey('video-call-status'),
                  style: AppTypography.bodyBold.copyWith(color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Partner avatar, name, "Crush Calls video call" and the running time.
class _CallHeader extends StatelessWidget {
  const _CallHeader({
    required this.profile,
    required this.time,
    this.showTimer = true,
    this.recorded = false,
  });

  final ProfileModel profile;
  final String time;
  final bool showTimer;

  /// An automatic call: the caller's video was recorded earlier.
  final bool recorded;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        14,
        AppDimensions.md,
        // Room for the floating self-preview on the right.
        132,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
            decoration: Glass.onPhoto(shape: BoxShape.rectangle),
            child: Row(
              children: [
                ClipOval(
                  child: SizedBox.square(
                    dimension: 44,
                    child: NetworkImageFallback(url: profile.imageUrl),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              profile.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.sectionTitle.copyWith(
                                color: Colors.white,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          if (showTimer) ...[
                            const SizedBox(width: AppDimensions.sm),
                            Text(
                              time,
                              key: const ValueKey('video-call-timer'),
                              style: AppTypography.bodyBold.copyWith(
                                color: Colors.white,
                                fontSize: 13,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 1),
                      Row(
                        children: [
                          const Icon(
                            Icons.lock_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              recorded
                                  ? AppStrings.recordedVideo
                                  : AppStrings.videoCallLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.captionSmall.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The user's own camera in a small rounded window (top right).
class _SelfPreview extends StatelessWidget {
  const _SelfPreview({
    required this.camera,
    required this.showCameraOff,
    required this.muted,
    required this.micLevel,
    this.onTap,
  });

  final CameraController? camera;
  final bool showCameraOff;
  final bool muted;
  final VoidCallback? onTap;

  /// Live microphone loudness (0..1) while unmuted.
  final ValueListenable<double> micLevel;

  static const double _width = 108;
  static const double _height = 156;

  @override
  Widget build(BuildContext context) {
    final c = camera;
    Widget content;
    if (c != null && c.value.isInitialized) {
      final preview = c.value.previewSize;
      content = preview == null
          ? CameraPreview(c)
          : FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              // previewSize is landscape; the window is portrait.
              child: SizedBox(
                width: preview.height,
                height: preview.width,
                child: CameraPreview(c),
              ),
            );
    } else {
      content = ColoredBox(
        color: AppColors.vipDarkSoft,
        child: Center(
          child: showCameraOff
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.videocam_off_rounded,
                      color: Colors.white70,
                      size: 24,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppStrings.videoCallCameraOff,
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                )
              : const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
        ),
      );
    }
    return Positioned(
      top: MediaQuery.paddingOf(context).top + AppDimensions.md,
      right: AppDimensions.lg,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
        key: const ValueKey('video-call-self-preview'),
        width: _width,
        height: _height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.85),
            width: 2,
          ),
          boxShadow: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 14),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppDimensions.radiusLg - 2),
          child: Stack(
            fit: StackFit.expand,
            children: [
              content,
              Positioned(
                left: 6,
                bottom: 6,
                child: muted
                    ? const CircleAvatar(
                        key: ValueKey('self-mic-off'),
                        radius: 11,
                        backgroundColor: Color(0x99000000),
                        child: Icon(
                          Icons.mic_off_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                      )
                    : _MicLevel(level: micLevel),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _CallControls extends StatelessWidget {
  const _CallControls({
    required this.muted,
    this.cameraOff = false,
    this.canToggleCamera = false,
    required this.canFlip,
    required this.onMute,
    this.onCameraToggle,
    required this.onFlip,
    required this.onEnd,
    this.showEmoji = false,
    this.emojiOpen = false,
    this.onEmojiToggle,
  });

  final bool muted;
  final bool cameraOff;
  final bool canToggleCamera;
  final bool canFlip;
  final bool showEmoji;
  final bool emojiOpen;
  final VoidCallback onMute;
  final VoidCallback? onCameraToggle;
  final VoidCallback onFlip;
  final VoidCallback onEnd;
  final VoidCallback? onEmojiToggle;

  @override
  Widget build(BuildContext context) {
    final compact = showEmoji;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, AppDimensions.lg),
      child: GlassBar(
        dark: true,
        radius: 34,
        // Video moves behind it.
        blur: false,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? AppDimensions.sm : AppDimensions.md,
          vertical: 14,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _ControlButton(
              key: const ValueKey('call-flip'),
              icon: Icons.cameraswitch_rounded,
              label: AppStrings.callFlip,
              active: false,
              compact: compact,
              onTap: canFlip ? onFlip : null,
            ),
            _ControlButton(
              key: const ValueKey('call-camera'),
              icon: cameraOff
                  ? Icons.videocam_off_rounded
                  : Icons.videocam_rounded,
              label: cameraOff
                  ? AppStrings.callCameraOn
                  : AppStrings.callCameraOff,
              active: cameraOff,
              compact: compact,
              onTap: canToggleCamera ? onCameraToggle : null,
            ),
            _ControlButton(
              key: const ValueKey('call-mute'),
              icon: muted ? Icons.mic_off_rounded : Icons.mic_rounded,
              label: muted ? AppStrings.callUnmute : AppStrings.callMute,
              active: muted,
              compact: compact,
              onTap: onMute,
            ),
            if (showEmoji)
              _ControlButton(
                key: const ValueKey('call-emoji'),
                icon: Icons.emoji_emotions_rounded,
                label: AppStrings.callEmoji,
                active: emojiOpen,
                compact: compact,
                onTap: onEmojiToggle,
              ),
            _ControlButton(
              key: const ValueKey('call-end'),
              icon: Icons.call_end_rounded,
              label: AppStrings.callEnd,
              background: const Color(0xFFE11D48),
              compact: compact,
              onTap: onEnd,
            ),
          ],
        ),
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.compact = false,
    this.background,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final bool compact;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final bg =
        background ??
        (active ? Colors.white : Colors.white.withValues(alpha: 0.22));
    final fg = background != null
        ? Colors.white
        : (active ? AppColors.vipDark : Colors.white);
    final size = compact ? 50.0 : 54.0;
    final iconSize = compact ? 22.0 : 26.0;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: bg,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: size,
                height: size,
                child: Icon(icon, color: fg, size: iconSize),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: AppTypography.caption.copyWith(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mic icon with three bars that follow the live microphone level.
class _MicLevel extends StatelessWidget {
  const _MicLevel({required this.level});

  final ValueListenable<double> level;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('self-mic-on'),
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0x99000000),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.mic_rounded, size: 13, color: Colors.white),
          const SizedBox(width: 3),
          ValueListenableBuilder<double>(
            valueListenable: level,
            builder: (context, value, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    margin: const EdgeInsets.only(left: 1.5),
                    width: 3,
                    height: 3 + 9 * ((value * 3 - i).clamp(0.0, 1.0)),
                    decoration: BoxDecoration(
                      color: AppColors.online,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
