import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/services/call_permissions.dart';
import '../../../core/services/video_call_engine.dart';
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
    this.ringTimeout = const Duration(seconds: 45),
    this.remoteGoneTimeout = const Duration(seconds: 8),
    this.tick = const Duration(seconds: 1),
  }) : super(const CallState()) {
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
    on<CallMuteToggled>(_onMute);
    on<CallSpeakerToggled>(_onSpeaker);
    on<CallCameraFlipped>((e, emit) => _engine.switchCamera());

    _subscriptions = [
      _repository.incomingCalls.listen((c) => add(_CallIncoming(c))),
      _repository.missedCalls.listen((id) => add(_CallMissed(id))),
      _repository.endedCalls.listen((c) => add(_CallEnded(c))),
      _engine.events.listen((e) => add(_CallEngineEvent(e))),
    ];
  }

  final CallRepository _repository;
  final VideoCallEngine _engine;
  final CallPermissions _permissions;

  /// Safety net if `call:missed` never arrives (server rings ~30s).
  final Duration ringTimeout;

  /// How long to wait for `call:ended` after the caller leaves the channel.
  final Duration remoteGoneTimeout;
  final Duration tick;

  late final List<StreamSubscription<Object?>> _subscriptions;
  Timer? _ringTimer;
  Timer? _remoteGoneTimer;
  StreamSubscription<void>? _clock;

  // Ringing.

  void _onIncoming(_CallIncoming event, Emitter<CallState> emit) {
    // A repeat of this call, or a second call while busy: keep one screen.
    if (state.phase != CallPhase.idle) return;
    final call = event.call;
    emit(
      CallState(phase: CallPhase.ringing, call: call, noticeId: state.noticeId),
    );
    _ringTimer?.cancel();
    _ringTimer = Timer(ringTimeout, () => add(_CallRingExpired(call.callId)));
  }

  void _onMissed(_CallMissed event, Emitter<CallState> emit) {
    if (state.call?.callId != event.callId) return;
    if (state.phase != CallPhase.ringing) return;
    _finishRinging(emit, AppStrings.callMissedFrom(state.call!.callerName));
  }

  void _onRingExpired(_CallRingExpired event, Emitter<CallState> emit) {
    if (state.call?.callId != event.callId) return;
    if (state.phase != CallPhase.ringing || state.isResponding) return;
    _finishRinging(emit, AppStrings.callMissedFrom(state.call!.callerName));
  }

  void _finishRinging(Emitter<CallState> emit, String message) {
    _ringTimer?.cancel();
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
    emit(state.copyWith(isResponding: true));
    _ringTimer?.cancel();
    try {
      await _repository.decline(call.callId);
      if (state.call?.callId != call.callId) return;
      emit(state.cleared());
    } catch (e) {
      // e.g. "Call is not pending": the call is over either way.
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
    emit(state.copyWith(isResponding: true));
    if (!await _permissions.request()) {
      // Still ringing: the partner can allow access and try again, or decline.
      if (state.call?.callId != call.callId) return;
      emit(
        state
            .copyWith(isResponding: false)
            .withNotice(AppStrings.callPermissionsNeeded, isError: true),
      );
      return;
    }
    final uid = _repository.localUid;
    if (uid == null) {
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
      if (state.call?.callId != call.callId) return;
      _ringTimer?.cancel();
      emit(
        state.cleared().withNotice(ApiException.messageOf(e), isError: true),
      );
      return;
    }
    // Ended or missed while the accept was in flight.
    if (state.call?.callId != call.callId) return;
    _ringTimer?.cancel();
    emit(
      state.copyWith(
        phase: CallPhase.connecting,
        isResponding: false,
        channel: join.channel,
      ),
    );
    try {
      await _engine.join(token: join.token, channel: join.channel, uid: uid);
    } catch (_) {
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
    if (call == null || !state.isInCall) return;
    switch (event.event) {
      case EngineJoined():
        emit(state.copyWith(phase: CallPhase.active));
      case EngineRemoteJoined(:final uid):
        _remoteGoneTimer?.cancel();
        emit(state.copyWith(remoteUid: uid, isReconnecting: false));
        _clock ??= Stream<void>.periodic(tick)
            .listen((_) => add(const _CallTicked()));
      case EngineRemoteLeft(:final uid, :final dropped):
        if (state.remoteUid != uid) return;
        emit(state.copyWith(remoteUid: null, isReconnecting: dropped));
        // The server normally sends call:ended; if it doesn't, hang up.
        _remoteGoneTimer?.cancel();
        _remoteGoneTimer = Timer(
          remoteGoneTimeout,
          () => add(_CallRemoteGone(call.callId)),
        );
      case EngineReconnecting():
        emit(state.copyWith(isReconnecting: true));
      case EngineReconnected():
        emit(state.copyWith(isReconnecting: false));
      case EngineFailed(:final message):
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
    await _endLocally(
      emit,
      call,
      message: _summary(null, CallEndReason.connectionLost),
    );
  }

  Future<void> _onHangUp(
    CallHangUpRequested event,
    Emitter<CallState> emit,
  ) async {
    final call = state.call;
    if (call == null || !state.isInCall) return;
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
    _stopTimers();
    emit(state.cleared().withNotice(message, isError: isError));
    await _engine.leave();
    try {
      await _repository.end(call.callId);
    } catch (_) {
      // Already ended on the server, or offline: the server cleans up.
    }
  }

  Future<void> _onEnded(_CallEnded event, Emitter<CallState> emit) async {
    final call = state.call;
    if (call == null || call.callId != event.ended.callId) return;
    if (state.phase == CallPhase.ringing) {
      // The user hung up before the partner answered.
      _finishRinging(emit, AppStrings.callMissedFrom(call.callerName));
      return;
    }
    final message = _summary(event.ended.durationSeconds, event.ended.reason);
    _stopTimers();
    emit(state.cleared().withNotice(message));
    await _engine.leave();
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
    if (!state.isInCall) return;
    final muted = !state.isMuted;
    emit(state.copyWith(isMuted: muted));
    await _engine.setMicrophoneMuted(muted);
  }

  Future<void> _onSpeaker(
    CallSpeakerToggled event,
    Emitter<CallState> emit,
  ) async {
    if (!state.isInCall) return;
    final on = !state.isSpeakerOn;
    emit(state.copyWith(isSpeakerOn: on));
    await _engine.setSpeakerphoneOn(on);
  }

  void _stopTimers() {
    _ringTimer?.cancel();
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
