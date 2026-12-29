import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/services/call_permissions.dart';
import '../../../core/services/video_call_engine.dart';
import '../../../core/utils/agora_debug_log.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/call_models.dart';
import '../../../data/models/partner_user.dart';
import '../../../data/repositories/call_repository.dart';

part 'outgoing_call_event.dart';
part 'outgoing_call_state.dart';

/// A call the partner starts from the Users tab: start → ring (10s, plus a
/// 1s grace) → connecting → active → ended (by either side or by the server).
///
/// One of these is created per call, scoped to the screen that shows it —
/// unlike [CallRepository]'s incoming-call flow (app-wide, one call at a
/// time), this is a user-initiated action with its own lifetime.
class OutgoingCallBloc extends Bloc<OutgoingCallEvent, OutgoingCallState> {
  OutgoingCallBloc({
    required PartnerUser user,
    required this._repository,
    required this._engine,
    this._permissions = const CallPermissions(),
    this.ringTimeout = const Duration(seconds: 10),
    this.connectGrace = const Duration(seconds: 1),
    this.remoteGoneTimeout = const Duration(seconds: 8),
    this.remoteQuitTimeout = const Duration(seconds: 1),
  }) : super(OutgoingCallState(user: user)) {
    on<OutgoingCallStarted>(_onStarted);
    on<OutgoingCallHangUpRequested>(_onHangUp);
    on<_OutgoingAccepted>(_onAccepted);
    on<_OutgoingDeclined>(_onDeclined);
    on<_OutgoingMissed>(_onMissed);
    on<_OutgoingEnded>(_onEnded);
    on<_OutgoingRingExpired>(_onRingExpired);
    on<_OutgoingGraceExpired>(_onGraceExpired);
    on<_OutgoingRemoteGone>(_onRemoteGone);
    on<_OutgoingEngineEvent>(_onEngine);
    on<_OutgoingTicked>(
      (e, emit) =>
          emit(state.copyWith(elapsedSeconds: state.elapsedSeconds + 1)),
    );
    on<_OutgoingEarningCredited>(_onEarningCredited);
    on<OutgoingCallMuteToggled>(_onMute);
    on<OutgoingCallCameraToggled>(_onCamera);
    on<OutgoingCallSpeakerToggled>(_onSpeaker);
    on<OutgoingCallCameraFlipped>((e, emit) => _engine.switchCamera());
    on<OutgoingCallEmojiSent>(_onEmojiSent);
    on<_OutgoingEmojisLoaded>(
      (e, emit) => emit(state.copyWith(emojis: e.emojis)),
    );
    on<_OutgoingEmojiReceived>(_onEmojiReceived);
    on<_OutgoingMediaStateReceived>(_onMediaStateReceived);

    _subscriptions = [
      _repository.acceptedCalls.listen((c) => add(_OutgoingAccepted(c))),
      _repository.declinedCalls.listen((id) => add(_OutgoingDeclined(id))),
      _repository.missedCalls.listen((id) => add(_OutgoingMissed(id))),
      _repository.endedCalls.listen((c) => add(_OutgoingEnded(c))),
      _repository.earningCredits.listen(
        (e) => add(_OutgoingEarningCredited(e)),
      ),
      _repository.emojiReactions.listen((e) => add(_OutgoingEmojiReceived(e))),
      _repository.mediaStates.listen((m) => add(_OutgoingMediaStateReceived(m))),
      _engine.events.listen((e) => add(_OutgoingEngineEvent(e))),
    ];
  }

  final CallRepository _repository;
  final VideoCallEngine _engine;
  final CallPermissions _permissions;

  /// How long to ring before the 1s grace window.
  final Duration ringTimeout;

  /// Extra time given after [ringTimeout] before giving up as unanswered.
  final Duration connectGrace;

  /// How long to wait for `call:ended` after the user drops unexpectedly.
  final Duration remoteGoneTimeout;

  /// Short grace before closing when the user intentionally leaves Agora.
  final Duration remoteQuitTimeout;

  late final List<StreamSubscription<Object?>> _subscriptions;
  bool _cancelRequested = false;
  DateTime? _lastEmojiTapAt;
  Timer? _ringTimer;
  Timer? _graceTimer;
  Timer? _remoteGoneTimer;
  StreamSubscription<void>? _clock;

  @override
  void onEvent(OutgoingCallEvent event) {
    super.onEvent(event);
    if (event is OutgoingCallStarted) {
      _cancelRequested = false;
    } else if (event is OutgoingCallHangUpRequested) {
      _cancelRequested = true;
    }
  }

  Future<void> _onStarted(
    OutgoingCallStarted event,
    Emitter<OutgoingCallState> emit,
  ) async {
    if (state.phase != OutgoingCallPhase.idle) return;
    logAgoraPartner(
      'OutgoingCallBloc: starting a call to userId=${state.user.id} '
      '(${state.user.name}) — asking for camera/microphone permission',
    );
    emit(state.copyWith(phase: OutgoingCallPhase.starting));
    if (!await _permissions.request()) {
      logAgoraPartner('camera/microphone permission DENIED — call aborted');
      emit(
        state
            .copyWith(phase: OutgoingCallPhase.ended)
            .withNotice(AppStrings.callPermissionsNeededToStart, isError: true),
      );
      return;
    }
    if (_cancelRequested) {
      logAgoraPartner('OutgoingCallBloc: cancelled while requesting permissions');
      emit(
        state
            .copyWith(phase: OutgoingCallPhase.ended)
            .withNotice(
              AppStrings.callNoAnswerFrom(state.user.name),
              unanswered: true,
            ),
      );
      return;
    }
    final uid = _repository.localUid;
    if (uid == null) {
      logAgoraPartner('ABORTING start: no valid Agora uid for this partner');
      emit(
        state
            .copyWith(phase: OutgoingCallPhase.ended)
            .withNotice(CallRepository.callJoinFailedMessage, isError: true),
      );
      return;
    }
    OutgoingCallStart start;
    try {
      start = await _repository.startCall(state.user.id);
    } catch (e) {
      logAgoraPartner('call:start FAILED for userId=${state.user.id}: $e');
      emit(
        state
            .copyWith(phase: OutgoingCallPhase.ended)
            .withNotice(ApiException.messageOf(e), isError: true),
      );
      return;
    }
    if (_cancelRequested) {
      logAgoraPartner(
        'OutgoingCallBloc: cancelled while call:start was in flight — '
        'ending callId=${start.callId} immediately',
      );
      await _sendEndSafely(start.callId);
      emit(
        state
            .copyWith(phase: OutgoingCallPhase.ended, callId: start.callId)
            .withNotice(
              AppStrings.callNoAnswerFrom(state.user.name),
              unanswered: true,
            ),
      );
      return;
    }
    logAgoraPartner(
      'call:start OK — callId=${start.callId} channel="${start.channel}" — '
      'ringing for ${ringTimeout.inSeconds}s',
    );
    emit(
      state.copyWith(
        phase: OutgoingCallPhase.ringing,
        callId: start.callId,
        channel: start.channel,
        token: start.token,
      ),
    );
    _ringTimer = Timer(ringTimeout, () => add(const _OutgoingRingExpired()));
  }

  void _onRingExpired(
    _OutgoingRingExpired event,
    Emitter<OutgoingCallState> emit,
  ) {
    if (state.phase != OutgoingCallPhase.ringing) return;
    logAgoraPartner(
      'callId=${state.callId}: ${ringTimeout.inSeconds}s ring window '
      'elapsed with no answer — giving ${connectGrace.inSeconds}s more',
    );
    _graceTimer = Timer(connectGrace, () => add(const _OutgoingGraceExpired()));
  }

  Future<void> _onGraceExpired(
    _OutgoingGraceExpired event,
    Emitter<OutgoingCallState> emit,
  ) async {
    if (state.phase != OutgoingCallPhase.ringing) return;
    logAgoraPartner(
      'callId=${state.callId}: still unanswered after the grace window — '
      'ending automatically',
    );
    await _endLocally(
      emit,
      notice: AppStrings.callNoAnswerFrom(state.user.name),
      unanswered: true,
    );
  }

  Future<void> _onAccepted(
    _OutgoingAccepted event,
    Emitter<OutgoingCallState> emit,
  ) async {
    if (state.callId != event.accepted.callId ||
        state.phase != OutgoingCallPhase.ringing) {
      return;
    }
    _ringTimer?.cancel();
    _graceTimer?.cancel();
    final uid = _repository.localUid;
    final channel = event.accepted.channel.isNotEmpty
        ? event.accepted.channel
        : state.channel;
    if (uid == null || channel == null || state.token == null) {
      await _endLocally(
        emit,
        notice: CallRepository.callJoinFailedMessage,
        isError: true,
      );
      return;
    }
    logAgoraPartner(
      'callId=${state.callId}: user accepted — joining Agora channel='
      '"$channel" uid=$uid',
    );
    emit(state.copyWith(phase: OutgoingCallPhase.connecting, channel: channel));
    unawaited(_loadEmojis());
    try {
      await _engine.join(token: state.token!, channel: channel, uid: uid);
    } catch (e) {
      logAgoraPartner('engine.join() THREW for channel="$channel": $e');
      await _endLocally(
        emit,
        notice: CallRepository.callJoinFailedMessage,
        isError: true,
      );
    }
  }

  Future<void> _onEngine(
    _OutgoingEngineEvent event,
    Emitter<OutgoingCallState> emit,
  ) async {
    if (!state.isInCall) return;
    switch (event.event) {
      case EngineJoined():
        logAgoraPartner(
          'callId=${state.callId}: local device joined — phase -> active',
        );
        emit(state.copyWith(phase: OutgoingCallPhase.active));
        final callId = state.callId!;
        unawaited(
          _repository
              .markJoined(callId)
              .then((_) {
                if (!isClosed && state.callId == callId && !state.isCameraOn) {
                  return _repository.sendMediaState(callId, isCameraOn: false);
                }
              })
              .catchError(
                (e) => logAgoraPartner('markJoined() failed (ignored): $e'),
              ),
        );
      case EngineRemoteJoined(:final uid):
        _remoteGoneTimer?.cancel();
        emit(state.copyWith(remoteUid: uid, isReconnecting: false));
        _clock ??= Stream<void>.periodic(const Duration(seconds: 1))
            .listen((_) => add(const _OutgoingTicked()));
      case EngineRemoteLeft(:final dropped):
        emit(state.copyWith(remoteUid: null, isReconnecting: dropped));
        final callId = state.callId;
        if (callId != null) {
          _remoteGoneTimer?.cancel();
          _remoteGoneTimer = Timer(
            dropped ? remoteGoneTimeout : remoteQuitTimeout,
            () => add(_OutgoingRemoteGone(callId, dropped: dropped)),
          );
        }
      case EngineReconnecting():
        emit(state.copyWith(isReconnecting: true));
      case EngineReconnected():
        _remoteGoneTimer?.cancel();
        emit(state.copyWith(isReconnecting: false));
      case EngineRemoteVideoMuted(:final uid, :final muted):
        if (state.remoteUid == uid) {
          emit(state.copyWith(isRemoteCameraOn: !muted));
        }
      case EngineFailed(:final message):
        logAgoraPartner('callId=${state.callId}: engine FAILED — $message');
        await _endLocally(emit, notice: message, isError: true);
    }
  }

  Future<void> _onRemoteGone(
    _OutgoingRemoteGone event,
    Emitter<OutgoingCallState> emit,
  ) async {
    if (!state.isInCall ||
        state.isEnding ||
        state.callId != event.callId ||
        state.remoteUid != null) {
      return;
    }
    logAgoraPartner(
      'callId=${event.callId}: no call:ended arrived after remote left '
      '(dropped=${event.dropped}) — ending locally',
    );
    await _endLocally(
      emit,
      notice: event.dropped
          ? AppStrings.callEndedConnectionLost
          : AppStrings.callEndedAfter(
              Formatters.duration(state.elapsedSeconds),
            ),
    );
  }

  Future<void> _onDeclined(
    _OutgoingDeclined event,
    Emitter<OutgoingCallState> emit,
  ) async {
    if (state.callId != event.callId) return;
    // Guards against a late/duplicate decline arriving after the call has
    // already ended locally (e.g. our own ring timeout) or been accepted —
    // without this, a stale event could re-emit "ended" and pop the call
    // screen a second time, after it (and its BuildContext) are already
    // gone.
    if (state.phase != OutgoingCallPhase.ringing || state.isEnding) return;
    await _endUnanswered(emit);
  }

  Future<void> _onMissed(
    _OutgoingMissed event,
    Emitter<OutgoingCallState> emit,
  ) async {
    if (state.callId != event.callId) return;
    if (state.phase != OutgoingCallPhase.ringing || state.isEnding) return;
    await _endUnanswered(emit);
  }

  /// The user never picked up (declined, missed, or the server timed out).
  Future<void> _endUnanswered(Emitter<OutgoingCallState> emit) async {
    _stopTimers();
    emit(state.copyWith(isEnding: true));
    await _engine.leave();
    // Another path (e.g. our own timeout) may have finished the call while
    // we awaited — never emit a second "ended", it would pop the screen twice.
    if (state.phase == OutgoingCallPhase.ended) return;
    emit(
      state
          .copyWith(phase: OutgoingCallPhase.ended, isEnding: false)
          .withNotice(
            AppStrings.callNoAnswerFrom(state.user.name),
            unanswered: true,
          ),
    );
  }

  Future<void> _onEnded(
    _OutgoingEnded event,
    Emitter<OutgoingCallState> emit,
  ) async {
    if (event.ended.callId.isNotEmpty &&
        state.callId != null &&
        state.callId != event.ended.callId) {
      return;
    }
    // A local end (hang up / timeout) is already in progress and will emit
    // the single "ended" itself.
    if (state.phase == OutgoingCallPhase.ended || state.isEnding) return;
    logAgoraPartner(
      'callId=${state.callId}: server sent call:ended — '
      'reason=${event.ended.reason}',
    );
    final wasUnanswered = state.phase == OutgoingCallPhase.ringing;
    _stopTimers();
    emit(state.copyWith(isEnding: true));
    // Leave the Agora channel (and release its video views) before the UI
    // acts on the "ended" phase and tears down the screen, so nothing is
    // left attached once this call's widgets are gone.
    await _leaveEngineSafely();
    if (state.phase == OutgoingCallPhase.ended) return;
    final message = switch (event.ended.reason) {
      CallEndReason.outOfDiamonds => AppStrings.callEndedOutOfDiamonds,
      CallEndReason.connectionLost => AppStrings.callEndedConnectionLost,
      _ => AppStrings.callEndedAfter(
        Formatters.duration(
          event.ended.durationSeconds ?? state.elapsedSeconds,
        ),
      ),
    };
    emit(
      state
          .copyWith(phase: OutgoingCallPhase.ended, isEnding: false)
          .withNotice(
            wasUnanswered
                ? AppStrings.callNoAnswerFrom(state.user.name)
                : message,
            unanswered: wasUnanswered,
          ),
    );
  }

  Future<void> _onHangUp(
    OutgoingCallHangUpRequested event,
    Emitter<OutgoingCallState> emit,
  ) async {
    if (state.phase == OutgoingCallPhase.ended || state.isEnding) return;
    await _endLocally(
      emit,
      notice: state.isInCall
          ? AppStrings.callEndedAfter(Formatters.duration(state.elapsedSeconds))
          : AppStrings.callNoAnswerFrom(state.user.name),
    );
  }

  /// Leaves the Agora channel (if joined), tells the server, and moves to
  /// [OutgoingCallPhase.ended] with a one-off [notice].
  ///
  /// Guarded against running twice (e.g. the ring timeout and a tapped
  /// Cancel landing at the same moment) so the call screen is never asked
  /// to pop a second time after it's already gone.
  Future<void> _endLocally(
    Emitter<OutgoingCallState> emit, {
    required String notice,
    bool isError = false,
    bool unanswered = false,
  }) async {
    if (state.phase == OutgoingCallPhase.ended || state.isEnding) return;
    _stopTimers();
    emit(state.copyWith(isEnding: true));
    final callId = state.callId;
    await Future.wait([
      _leaveEngineSafely(),
      if (callId != null) _sendEndSafely(callId),
    ]);
    // A server event may have ended the call while we awaited above.
    if (state.phase == OutgoingCallPhase.ended) return;
    emit(
      state
          .copyWith(phase: OutgoingCallPhase.ended, isEnding: false)
          .withNotice(notice, isError: isError, unanswered: unanswered),
    );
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
      logAgoraPartner('call:end for callId=$callId failed (ignored): $e');
    }
  }

  Future<void> _onMute(
    OutgoingCallMuteToggled event,
    Emitter<OutgoingCallState> emit,
  ) async {
    final callId = state.callId;
    if (callId == null || !state.isInCall) return;
    final muted = !state.isMuted;
    emit(state.copyWith(isMuted: muted));
    await _engine.setMicrophoneMuted(muted);
    unawaited(_repository.sendMediaState(callId, isMicOn: !muted));
  }

  // Partner camera is always ON; turning it off is disabled.
  Future<void> _onCamera(
    OutgoingCallCameraToggled event,
    Emitter<OutgoingCallState> emit,
  ) async {}

  void _onMediaStateReceived(
    _OutgoingMediaStateReceived event,
    Emitter<OutgoingCallState> emit,
  ) {
    if (!state.isInCall || state.phase == OutgoingCallPhase.ended) return;
    final media = event.mediaState;
    if (media.callId.isNotEmpty &&
        state.callId != null &&
        media.callId != state.callId) {
      return;
    }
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
    OutgoingCallSpeakerToggled event,
    Emitter<OutgoingCallState> emit,
  ) async {}

  void _onEarningCredited(
    _OutgoingEarningCredited event,
    Emitter<OutgoingCallState> emit,
  ) {
    if (!state.isInCall) return;
    if (event.credit.callId.isNotEmpty &&
        state.callId != null &&
        event.credit.callId != state.callId) {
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
    if (!isClosed && state.phase != OutgoingCallPhase.ended) {
      add(_OutgoingEmojisLoaded(emojis));
    }
  }

  void _onEmojiSent(
    OutgoingCallEmojiSent event,
    Emitter<OutgoingCallState> emit,
  ) {
    final callId = state.callId;
    if (callId == null || !state.isInCall) return;
    final now = DateTime.now();
    if (_lastEmojiTapAt != null &&
        now.difference(_lastEmojiTapAt!) < const Duration(milliseconds: 300)) {
      return;
    }
    _lastEmojiTapAt = now;
    final optimistic = CallEmojiReaction(
      callId: callId,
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
    unawaited(_repository.sendEmoji(callId, event.emoji));
  }

  void _onEmojiReceived(
    _OutgoingEmojiReceived event,
    Emitter<OutgoingCallState> emit,
  ) {
    if (!state.isInCall || state.phase == OutgoingCallPhase.ended) return;
    final reaction = event.reaction;
    if (reaction.callId.isNotEmpty &&
        state.callId != null &&
        reaction.callId != state.callId) {
      return;
    }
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
    _graceTimer?.cancel();
    _remoteGoneTimer?.cancel();
    _clock?.cancel();
    _clock = null;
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
