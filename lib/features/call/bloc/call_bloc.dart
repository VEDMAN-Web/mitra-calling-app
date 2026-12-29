import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/services/call_permissions.dart';
import '../../../core/services/sound_service.dart';
import '../../../core/services/video_call_engine.dart';
import '../../../core/utils/agora_debug_log.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/call_models.dart';
import '../../../data/repositories/call_repository.dart';

part 'call_event.dart';
part 'call_state.dart';

/// The partner's video calls, app-wide: ringing → accept/decline →
/// connecting → active → ended.
///
/// There is one instance for the whole app, so there is only ever one call,
/// one set of socket listeners and one Agora engine. The app shell opens
/// and closes the call screens from [CallState.phase]. The partner only
/// answers calls; nothing here can start one.
class CallBloc extends Bloc<CallEvent, CallState> {
  CallBloc({
    required this._repository,
    required this._engine,
    this._permissions = const CallPermissions(),
    SoundService soundService = const PlatformSoundService(),
    this.ringTimeout = const Duration(seconds: 45),
    this.remoteGoneTimeout = const Duration(seconds: 8),
    this.remoteQuitTimeout = const Duration(seconds: 1),
    this.tick = const Duration(seconds: 1),
  }) : _sound = soundService,
       super(const CallState()) {
    on<_CallIncoming>(_onIncoming);
    on<_CallMissed>(_onMissed);
    on<_CallEnded>(_onEnded);
    on<_CallRingExpired>(_onRingExpired);
    on<CallAcceptRequested>(_onAccept);
    on<CallDeclineRequested>(_onDecline);
    on<CallHangUpRequested>(_onHangUp);
    on<_CallEngineEvent>(_onEngine);
    on<_CallRemoteGone>(_onRemoteGone);
    on<_CallTicked>(
      (e, emit) =>
          emit(state.copyWith(elapsedSeconds: state.elapsedSeconds + 1)),
    );
    on<_CallEarningCredited>(_onEarningCredited);
    on<CallMuteToggled>(_onMute);
    on<CallCameraToggled>(_onCamera);
    on<CallSpeakerToggled>(_onSpeaker);
    on<CallCameraFlipped>((e, emit) => _engine.switchCamera());
    on<CallEmojiSent>(_onEmojiSent);
    on<_CallEmojisLoaded>(
      (e, emit) => emit(state.copyWith(emojis: e.emojis)),
    );
    on<_CallEmojiReceived>(_onEmojiReceived);
    on<_CallMediaStateReceived>(_onMediaStateReceived);

    _subscriptions = [
      _repository.incomingCalls.listen((c) => add(_CallIncoming(c))),
      _repository.missedCalls.listen((id) {
        _markTerminated(id);
        add(_CallMissed(id));
      }),
      _repository.endedCalls.listen((c) {
        if (c.callId.isNotEmpty) _markTerminated(c.callId);
        add(_CallEnded(c));
      }),
      _repository.earningCredits.listen((e) => add(_CallEarningCredited(e))),
      _repository.emojiReactions.listen((e) => add(_CallEmojiReceived(e))),
      _repository.mediaStates.listen((m) => add(_CallMediaStateReceived(m))),
      _engine.events.listen((e) => add(_CallEngineEvent(e))),
    ];
    logAgoraPartner(
      'CallBloc created — listeners attached for call:incoming, '
      'call:missed, call:ended and the Agora engine',
    );
  }

  final CallRepository _repository;
  final VideoCallEngine _engine;
  final CallPermissions _permissions;
  final SoundService _sound;

  /// Safety net if `call:missed` never arrives (server rings ~30s).
  final Duration ringTimeout;

  /// How long to wait for `call:ended` after the caller drops unexpectedly.
  final Duration remoteGoneTimeout;

  /// Short grace before closing when the caller intentionally leaves Agora.
  final Duration remoteQuitTimeout;
  final Duration tick;

  late final List<StreamSubscription<Object?>> _subscriptions;
  final Set<String> _terminatedCallIds = {};
  DateTime? _lastEmojiTapAt;
  Timer? _ringTimer;
  Timer? _remoteGoneTimer;
  StreamSubscription<void>? _clock;

  void _markTerminated(String callId) {
    if (_terminatedCallIds.length >= 20) {
      _terminatedCallIds.remove(_terminatedCallIds.first);
    }
    _terminatedCallIds.add(callId);
  }

  // Ringing.

  void _onIncoming(_CallIncoming event, Emitter<CallState> emit) {
    // A repeat of this call, or a second call while busy: keep one screen.
    if (state.phase != CallPhase.idle) {
      logAgoraPartner(
        'call:incoming for callId=${event.call.callId} ignored — '
        'already in phase ${state.phase} (busy or duplicate event)',
      );
      return;
    }
    final call = event.call;
    logAgoraPartner(
      'incoming call accepted into the ringing phase — callId=${call.callId} '
      'from callerId=${call.callerId} (${call.callerName})',
    );
    emit(
      CallState(phase: CallPhase.ringing, call: call, noticeId: state.noticeId),
    );
    unawaited(_sound.startRingtone());
    _ringTimer?.cancel();
    _ringTimer = Timer(ringTimeout, () => add(_CallRingExpired(call.callId)));
  }

  void _onMissed(_CallMissed event, Emitter<CallState> emit) {
    if (state.call?.callId != event.callId) return;
    if (state.phase != CallPhase.ringing &&
        !(state.phase == CallPhase.connecting && state.remoteUid == null)) {
      return;
    }
    logAgoraPartner(
      'callId=${event.callId}: server sent call:missed — closing the '
      'ringing screen',
    );
    _finishRinging(emit, AppStrings.callMissedFrom(state.call!.callerName));
  }

  void _onRingExpired(_CallRingExpired event, Emitter<CallState> emit) {
    if (state.call?.callId != event.callId) return;
    if (state.phase != CallPhase.ringing || state.isResponding) return;
    logAgoraPartner(
      'callId=${event.callId}: our own ${ringTimeout.inSeconds}s ring '
      'timeout fired without a call:missed/call:ended from the server',
    );
    _finishRinging(emit, AppStrings.callMissedFrom(state.call!.callerName));
  }

  void _finishRinging(Emitter<CallState> emit, String message) {
    _ringTimer?.cancel();
    unawaited(_sound.stopRingtone());
    emit(state.cleared().withNotice(message));
  }

  Future<void> _onDecline(
    CallDeclineRequested event,
    Emitter<CallState> emit,
  ) async {
    final call = state.call;
    if (call == null ||
        state.phase != CallPhase.ringing ||
        state.isResponding) {
      return;
    }
    logAgoraPartner('Decline tapped for callId=${call.callId}');
    unawaited(_sound.stopRingtone());
    emit(state.copyWith(isResponding: true));
    _ringTimer?.cancel();
    try {
      await _repository.decline(call.callId);
      if (state.call?.callId != call.callId) return;
      emit(state.cleared());
    } catch (e) {
      // e.g. "Call is not pending": the call is over either way.
      logAgoraPartner(
        'decline() for callId=${call.callId} returned an error (the call '
        'was likely already over): ${ApiException.messageOf(e)}',
      );
      if (state.call?.callId != call.callId) return;
      emit(
        state.cleared().withNotice(ApiException.messageOf(e), isError: true),
      );
    }
  }

  // Connecting.

  Future<void> _onAccept(
    CallAcceptRequested event,
    Emitter<CallState> emit,
  ) async {
    final call = state.call;
    if (call == null ||
        state.phase != CallPhase.ringing ||
        state.isResponding) {
      return;
    }
    logAgoraPartner(
      'Accept tapped for callId=${call.callId} — asking for '
      'camera/microphone permission',
    );
    emit(state.copyWith(isResponding: true));
    if (!await _permissions.request()) {
      logAgoraPartner(
        'camera/microphone permission DENIED — call stays ringing',
      );
      // Still ringing: the partner can allow access and try again, or decline.
      if (state.call?.callId != call.callId) return;
      emit(
        state
            .copyWith(isResponding: false)
            .withNotice(AppStrings.callPermissionsNeeded, isError: true),
      );
      return;
    }
    if (_terminatedCallIds.contains(call.callId) ||
        state.call?.callId != call.callId) {
      unawaited(_sound.stopRingtone());
      logAgoraPartner(
        'accept() aborted for callId=${call.callId} — call ended while '
        'requesting permissions',
      );
      return;
    }
    logAgoraPartner('permission granted — validating partner id / Agora uid');
    final uid = _repository.localUid;
    if (uid == null) {
      unawaited(_sound.stopRingtone());
      logAgoraPartner(
        'ABORTING accept: no valid Agora uid for this partner, cannot join',
      );
      emit(
        state
            .copyWith(isResponding: false)
            .withNotice(CallRepository.callJoinFailedMessage, isError: true),
      );
      return;
    }

    final CallJoinInfo join;
    try {
      join = await _repository.accept(call.callId);
    } catch (e) {
      logAgoraPartner(
        'call:respond(accept=true) FAILED for callId=${call.callId}: '
        '${ApiException.messageOf(e)}',
      );
      if (state.call?.callId != call.callId) return;
      _ringTimer?.cancel();
      unawaited(_sound.stopRingtone());
      emit(
        state.cleared().withNotice(ApiException.messageOf(e), isError: true),
      );
      return;
    }
    // Ended or missed while the accept was in flight.
    if (_terminatedCallIds.contains(call.callId) ||
        state.call?.callId != call.callId) {
      unawaited(_sound.stopRingtone());
      logAgoraPartner(
        'accept() for callId=${call.callId} resolved but the call is no '
        'longer current (missed/ended meanwhile) — not joining Agora',
      );
      return;
    }
    _ringTimer?.cancel();
    unawaited(_sound.stopRingtone());
    emit(
      state.copyWith(
        phase: CallPhase.connecting,
        isResponding: false,
        channel: join.channel,
      ),
    );
    unawaited(_loadEmojis());
    logAgoraPartner(
      'joining Agora channel="${join.channel}" uid=$uid '
      'token=${join.token.length} chars',
    );
    try {
      await _engine.join(token: join.token, channel: join.channel, uid: uid);
      logAgoraPartner(
        'engine.join() call returned normally for channel="${join.channel}" '
        '(join success/failure is reported separately via engine events)',
      );
    } catch (e) {
      logAgoraPartner('engine.join() THREW for channel="${join.channel}": $e');
      if (state.call?.callId != call.callId) return;
      await _endLocally(
        emit,
        call,
        message: CallRepository.callJoinFailedMessage,
        isError: true,
      );
    }
  }

  // In the call.

  Future<void> _onEngine(
    _CallEngineEvent event,
    Emitter<CallState> emit,
  ) async {
    final call = state.call;
    if (call == null || !state.isInCall) {
      logAgoraPartner(
        'engine event ${event.event.runtimeType} ignored — no active call '
        '(phase=${state.phase})',
      );
      return;
    }
    switch (event.event) {
      case EngineJoined():
        logAgoraPartner(
          'callId=${call.callId}: local device joined the channel — phase '
          '-> active',
        );
        emit(state.copyWith(phase: CallPhase.active));
        // Tells the server this side has joined, so billing (and the
        // partner's earnings) can start once the user has too.
        unawaited(
          _repository
              .markJoined(call.callId)
              .then((_) {
                if (!isClosed &&
                    state.call?.callId == call.callId &&
                    !state.isCameraOn) {
                  return _repository.sendMediaState(
                    call.callId,
                    isCameraOn: false,
                  );
                }
              })
              .catchError(
                (e) => logAgoraPartner('markJoined() failed (ignored): $e'),
              ),
        );
      case EngineRemoteJoined(:final uid):
        logAgoraPartner('callId=${call.callId}: remote user joined — uid=$uid');
        _remoteGoneTimer?.cancel();
        emit(state.copyWith(remoteUid: uid, isReconnecting: false));
        _clock ??= Stream<void>.periodic(tick)
            .listen((_) => add(const _CallTicked()));
      case EngineRemoteLeft(:final uid, :final dropped):
        if (state.remoteUid != uid) {
          logAgoraPartner(
            'callId=${call.callId}: remote left uid=$uid but current '
            'remoteUid is ${state.remoteUid} — ignoring stale event',
          );
          return;
        }
        logAgoraPartner(
          'callId=${call.callId}: remote user left — uid=$uid '
          'dropped=$dropped',
        );
        emit(state.copyWith(remoteUid: null, isReconnecting: dropped));
        // If the user explicitly left Agora (dropped == false), end after a
        // short grace if call:ended doesn't arrive first; if dropped == true,
        // wait the full reconnect window.
        _remoteGoneTimer?.cancel();
        _remoteGoneTimer = Timer(
          dropped ? remoteGoneTimeout : remoteQuitTimeout,
          () => add(_CallRemoteGone(call.callId, dropped: dropped)),
        );
      case EngineReconnecting():
        logAgoraPartner('callId=${call.callId}: engine is reconnecting');
        emit(state.copyWith(isReconnecting: true));
      case EngineReconnected():
        logAgoraPartner('callId=${call.callId}: engine reconnected');
        emit(state.copyWith(isReconnecting: false));
      case EngineRemoteVideoMuted(:final uid, :final muted):
        if (state.remoteUid == uid) {
          emit(state.copyWith(isRemoteCameraOn: !muted));
        }
      case EngineFailed(:final message):
        logAgoraPartner(
          'callId=${call.callId}: engine FAILED — $message — ending the call',
        );
        await _endLocally(emit, call, message: message, isError: true);
    }
  }

  Future<void> _onRemoteGone(
    _CallRemoteGone event,
    Emitter<CallState> emit,
  ) async {
    final call = state.call;
    if (call == null || call.callId != event.callId || !state.isInCall) return;
    if (state.remoteUid != null) return;
    logAgoraPartner(
      'callId=${event.callId}: no call:ended arrived after remote left '
      '(dropped=${event.dropped}) — ending locally',
    );
    await _endLocally(
      emit,
      call,
      message: _summary(
        null,
        event.dropped ? CallEndReason.connectionLost : CallEndReason.hangup,
      ),
    );
  }

  Future<void> _onHangUp(
    CallHangUpRequested event,
    Emitter<CallState> emit,
  ) async {
    final call = state.call;
    if (call == null || !state.isInCall) return;
    logAgoraPartner('callId=${call.callId}: partner tapped End');
    await _endLocally(
      emit,
      call,
      message: _summary(null, CallEndReason.hangup),
    );
  }

  /// Leaves the channel and tells the server (`call:end`); the server then
  /// sends `call:ended`, which is ignored because the call is already gone.
  Future<void> _endLocally(
    Emitter<CallState> emit,
    IncomingCall call, {
    required String message,
    bool isError = false,
  }) async {
    logAgoraPartner(
      'callId=${call.callId}: ending locally and leaving the Agora channel '
      '— reason: $message',
    );
    _stopTimers();
    emit(state.cleared().withNotice(message, isError: isError));
    // Emit call:end immediately in parallel with leaving Agora so the user's
    // call cuts right away even if engine teardown fails or takes time.
    await Future.wait([
      _leaveEngineSafely(),
      _sendEndSafely(call.callId),
    ]);
  }

  Future<void> _leaveEngineSafely() async {
    try {
      await _engine.leave();
    } catch (e) {
      logAgoraPartner('engine.leave() error during end (ignored): $e');
    }
  }

  Future<void> _sendEndSafely(String callId) async {
    try {
      await _repository.end(callId);
    } catch (e) {
      // Already ended on the server, or offline: the server cleans up.
      logAgoraPartner(
        'call:end for callId=$callId failed (likely already over '
        'on the server): $e',
      );
    }
  }

  Future<void> _onEnded(_CallEnded event, Emitter<CallState> emit) async {
    final call = state.call;
    if (call == null) {
      logAgoraPartner(
        'call:ended for callId=${event.ended.callId} arrived while idle — '
        'ignoring',
      );
      return;
    }
    if (event.ended.callId.isNotEmpty && call.callId != event.ended.callId) {
      logAgoraPartner(
        'call:ended for callId=${event.ended.callId} does not match the '
        'current call (${call.callId}) — ignoring',
      );
      return;
    }
    if (state.phase == CallPhase.ringing) {
      // The user hung up before the partner answered.
      logAgoraPartner(
        'callId=${call.callId}: call:ended while still ringing — treating '
        'as missed',
      );
      _finishRinging(emit, AppStrings.callMissedFrom(call.callerName));
      return;
    }
    logAgoraPartner(
      'callId=${call.callId}: server sent call:ended — '
      'reason=${event.ended.reason} durationSeconds='
      '${event.ended.durationSeconds} — leaving the Agora channel',
    );
    final message = _summary(event.ended.durationSeconds, event.ended.reason);
    _stopTimers();
    emit(state.cleared().withNotice(message));
    await _leaveEngineSafely();
  }

  /// "Call ended • 02:15", or why it ended.
  String _summary(int? serverSeconds, CallEndReason reason) => switch (reason) {
    CallEndReason.outOfDiamonds => AppStrings.callEndedOutOfDiamonds,
    CallEndReason.connectionLost => AppStrings.callEndedConnectionLost,
    _ => AppStrings.callEndedAfter(
      Formatters.duration(serverSeconds ?? state.elapsedSeconds),
    ),
  };

  // Controls.

  Future<void> _onMute(CallMuteToggled event, Emitter<CallState> emit) async {
    final call = state.call;
    if (call == null || !state.isInCall) return;
    final muted = !state.isMuted;
    emit(state.copyWith(isMuted: muted));
    await _engine.setMicrophoneMuted(muted);
    unawaited(_repository.sendMediaState(call.callId, isMicOn: !muted));
  }

  // Partner camera is always ON; turning it off is disabled.
  Future<void> _onCamera(
    CallCameraToggled event,
    Emitter<CallState> emit,
  ) async {}

  void _onMediaStateReceived(
    _CallMediaStateReceived event,
    Emitter<CallState> emit,
  ) {
    final call = state.call;
    if (call == null || !state.isInCall) return;
    final media = event.mediaState;
    if (media.callId.isNotEmpty && media.callId != call.callId) return;
    if (media.isFromPartner(_repository.partnerId)) return;
    emit(
      state.copyWith(
        isRemoteCameraOn: media.isCameraOn ?? state.isRemoteCameraOn,
        isRemoteMicOn: media.isMicOn ?? state.isRemoteMicOn,
      ),
    );
  }

  // Speaker stays always ON; volume is managed via phone hardware buttons.
  Future<void> _onSpeaker(
    CallSpeakerToggled event,
    Emitter<CallState> emit,
  ) async {}

  void _onEarningCredited(
    _CallEarningCredited event,
    Emitter<CallState> emit,
  ) {
    final call = state.call;
    if (call == null || !state.isInCall) return;
    if (event.credit.callId.isNotEmpty &&
        event.credit.callId != call.callId) {
      return;
    }
    emit(
      state.copyWith(
        earnedPaise: state.earnedPaise + event.credit.amountPaise,
      ),
    );
  }

  Future<void> _loadEmojis() async {
    final emojis = await _repository.fetchCallEmojis(forceRefresh: true);
    if (!isClosed && state.isInCall) {
      add(_CallEmojisLoaded(emojis));
    }
  }

  void _onEmojiSent(CallEmojiSent event, Emitter<CallState> emit) {
    final call = state.call;
    if (call == null || !state.isInCall) return;
    final now = DateTime.now();
    if (_lastEmojiTapAt != null &&
        now.difference(_lastEmojiTapAt!) < const Duration(milliseconds: 300)) {
      return;
    }
    _lastEmojiTapAt = now;
    final optimistic = CallEmojiReaction(
      callId: call.callId,
      emojiId: event.emoji.id,
      emoji: event.emoji.emoji,
      label: event.emoji.label,
      senderRole: 'partner',
      senderId: _repository.partnerId,
      sentAt: now,
    );
    emit(
      state.copyWith(
        lastEmojiReaction: optimistic,
        emojiSeq: state.emojiSeq + 1,
      ),
    );
    unawaited(_repository.sendEmoji(call.callId, event.emoji));
  }

  void _onEmojiReceived(
    _CallEmojiReceived event,
    Emitter<CallState> emit,
  ) {
    final call = state.call;
    if (call == null || !state.isInCall) return;
    final reaction = event.reaction;
    if (reaction.callId.isNotEmpty && reaction.callId != call.callId) return;
    // Skip the echoed broadcast for our own tap (already animated optimistically).
    if (reaction.isFromPartner(_repository.partnerId)) return;
    emit(
      state.copyWith(
        lastEmojiReaction: reaction,
        emojiSeq: state.emojiSeq + 1,
      ),
    );
  }

  void _stopTimers() {
    _ringTimer?.cancel();
    _remoteGoneTimer?.cancel();
    _clock?.cancel();
    _clock = null;
    unawaited(_sound.stopRingtone());
  }

  @override
  Future<void> close() async {
    _stopTimers();
    for (final s in _subscriptions) {
      await s.cancel();
    }
    await _engine.leave();
    return super.close();
  }
}
