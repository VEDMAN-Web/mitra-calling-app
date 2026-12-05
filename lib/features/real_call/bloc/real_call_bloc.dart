import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/call/real_call_engine.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/chat_log.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../core/permissions/permission_service.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/real_call_repository.dart';

part 'real_call_event.dart';
part 'real_call_state.dart';

/// A real video call (the videos API answered `flag: "real"`), over the
/// documented socket events and an Agora channel:
///
/// `call:start {partnerId}` → ack `{call, channel, token}` → ringing →
/// `call:accepted` → join the channel with that token → `call:joined
/// {callId}` once Agora confirms the join (per-minute billing on the
/// server waits for this from both sides) → in call, with `diamondBalance`
/// updated live from `call:diamonds_deducted` → `call:ended` (or End, or
/// [realCallDuration] (60 s) passing: both send `call:end {callId}`).
/// `call:declined` and `call:missed` close the ringing screen.
///
/// The call log is written by the server for these calls, so nothing is
/// posted to the call-log API.
class RealCallBloc extends Bloc<RealCallEvent, RealCallState> {
  RealCallBloc({
    required RealCallRepository repository,
    required RealCallEngine engine,
    required PermissionService permissions,
    this.realCallDuration = const Duration(seconds: 60),
    this.noAnswerTimeout = const Duration(seconds: 10),
  }) : _repository = repository,
       _engine = engine,
       _permissions = permissions,
       super(const RealCallState()) {
    on<RealCallRequested>(_onRequested);
    on<RealCallEndPressed>(_onEndPressed);
    on<RealCallCancelSilently>(_onCancelSilently);
    on<RealCallMuteToggled>(_onMuteToggled);
    on<RealCallCameraFlipped>((_, _) => _engine.switchCamera());
    on<_RealCallSocketEvent>(_onSocketEvent);
    on<_RealCallEngineEvent>(_onEngineEvent);
    on<_RealCallTick>(
      (_, emit) => emit(state.copyWith(seconds: state.seconds + 1)),
    );
    on<_RealCallNoAnswerTimedOut>(_onNoAnswerTimedOut);
    _subscriptions = [
      _repository.events.listen((e) => add(_RealCallSocketEvent(e))),
      _engine.events.listen((e) => add(_RealCallEngineEvent(e))),
    ];
  }

  final RealCallRepository _repository;
  final RealCallEngine _engine;
  final PermissionService _permissions;
  late final List<StreamSubscription<Object?>> _subscriptions;

  String? _callId;
  String _channel = '';
  String _token = '';

  /// How long a real call is kept up before it ends itself (60 s unless a
  /// test overrides it).
  final Duration realCallDuration;

  /// How long the connecting screen waits for `call:accepted` before falling
  /// back to that partner's video (10 s unless a test overrides it).
  final Duration noAnswerTimeout;

  /// End was pressed before `call:start` was answered.
  bool _cancelRequested = false;

  /// [RealCallCancelSilently] arrived before `call:start` was answered: the
  /// call ends quietly (no message) once the ack arrives.
  bool _cancelSilently = false;
  Timer? _ticker;

  /// Auto-ends the call after [realCallDuration] in the channel.
  Timer? _autoEndTimer;

  /// Ends the connecting wait after [noAnswerTimeout] with no answer yet.
  Timer? _noAnswerTimer;

  Future<void> _onRequested(
    RealCallRequested event,
    Emitter<RealCallState> emit,
  ) async {
    if (state.isCallActive) return;
    final profile = event.profile;
    _cancelRequested = false;
    _cancelSilently = false;
    _callId = null;
    ChatLog.log('CALL_REAL', 'start: partnerId=${profile.id}');
    ChatLog.log(
      ChatLog.agora,
      'call initiation -> partnerId=${profile.id} partnerName=${profile.name}',
    );
    emit(RealCallState(status: RealCallStatus.starting, profile: profile));

    if (!await _ensureMediaPermissions()) {
      ChatLog.log(
        ChatLog.agora,
        'call aborted: camera/microphone permission not granted',
      );
      _finish(emit, AppStrings.realCallPermissionNeeded);
      return;
    }
    _repository.ensureConnected();
    ChatLog.log(
      ChatLog.agora,
      'requesting call:start ack for partnerId=${profile.id}',
    );
    try {
      final ack = await _repository.startCall(profile.id);
      _callId = ack.callId;
      _channel = ack.channel;
      _token = ack.token;
      ChatLog.log(
        'CALL_REAL',
        'call:start ok callId=${ack.callId} channel=${ack.channel}',
      );
      ChatLog.log(
        ChatLog.agora,
        'call:start ack -> callId=${ack.callId} channel=${ack.channel} '
        'tokenReceived=${ack.token.isNotEmpty} tokenLength=${ack.token.length}',
      );
    } catch (e, stack) {
      ChatLog.failure('call:start failed', e, stack);
      ChatLog.log(ChatLog.agora, 'call:start FAILED: $e');
      _finish(emit, e is ApiException ? e.message : AppStrings.realCallFailed);
      return;
    }
    if (emit.isDone) return;
    if (_cancelRequested) {
      await _endOnServer(_callId!);
      final silent = _cancelSilently;
      _cancelSilently = false;
      _finish(emit, AppStrings.realCallCancelled, silent: silent);
      return;
    }
    emit(state.copyWith(status: RealCallStatus.ringing));
    // Keeps the connecting screen up; falls back to a video if the partner
    // has not answered by then (Condition C: never assumed, always asked).
    _noAnswerTimer?.cancel();
    _noAnswerTimer = Timer(noAnswerTimeout, () {
      if (!isClosed) add(const _RealCallNoAnswerTimedOut());
    });
  }

  Future<bool> _ensureMediaPermissions() async {
    for (final p in [AppPermission.camera, AppPermission.microphone]) {
      var result = await _permissions.status(p);
      if (result != PermissionResult.granted) {
        result = await _permissions.request(p);
      }
      if (result != PermissionResult.granted) {
        ChatLog.log(ChatLog.error, 'call: ${p.name} permission ${result.name}');
        return false;
      }
    }
    return true;
  }

  Future<void> _onSocketEvent(
    _RealCallSocketEvent e,
    Emitter<RealCallState> emit,
  ) async {
    final id = _callId;
    // Events of another call (or after this one ended) are not ours.
    if (!state.isCallActive || id == null || e.event.callId != id) return;
    switch (e.event.name) {
      case 'call:accepted':
        if (state.status != RealCallStatus.ringing) return;
        _noAnswerTimer?.cancel();
        emit(state.copyWith(status: RealCallStatus.connecting));
        final channel = '${e.event.data['channel'] ?? ''}';
        final joinChannel = channel.isEmpty ? _channel : channel;
        final uid = agoraUidFromId(_repository.userId ?? '');
        ChatLog.log(
          ChatLog.agora,
          'call:accepted -> joining channel=$joinChannel uid=$uid '
          'callId=$id',
        );
        try {
          await _engine.join(channel: joinChannel, token: _token, uid: uid);
          ChatLog.log(
            ChatLog.agora,
            'engine.join() returned normally for channel=$joinChannel',
          );
        } catch (err, stack) {
          ChatLog.failure('joining the Agora channel failed', err, stack);
          ChatLog.log(
            ChatLog.agora,
            'JOIN FAILED channel=$joinChannel uid=$uid error=$err',
          );
          await _endOnServer(id);
          _finish(emit, AppStrings.realCallFailed);
        }
      case 'call:declined':
        ChatLog.log(ChatLog.agora, 'call:declined callId=$id');
        _finish(emit, AppStrings.realCallDeclined);
      case 'call:missed':
        ChatLog.log(ChatLog.agora, 'call:missed callId=$id');
        _finish(emit, AppStrings.realCallNoAnswer);
      case 'call:ended':
        final seconds = e.event.data['durationSeconds'];
        final reason = '${e.event.data['reason'] ?? ''}';
        ChatLog.log(
          ChatLog.agora,
          'call:ended callId=$id reason=$reason durationSeconds=$seconds',
        );
        _finish(
          emit,
          _endedMessage(
            reason,
            seconds is num ? seconds.toInt() : state.seconds,
          ),
        );
      case 'call:diamonds_deducted':
        final balance = e.event.data['diamondBalance'];
        if (balance is num) {
          ChatLog.log(
            ChatLog.agora,
            'call:diamonds_deducted callId=$id '
            'diamondsCharged=${e.event.data['diamondsCharged']} '
            'diamondBalance=$balance',
          );
          emit(state.copyWith(diamondBalance: balance.toInt()));
        }
    }
  }

  void _onEngineEvent(_RealCallEngineEvent e, Emitter<RealCallState> emit) {
    if (!state.isCallActive) return;
    switch (e.event) {
      case RealCallJoined():
        ChatLog.log(ChatLog.agora, 'engine event: local user joined channel');
        if (state.status != RealCallStatus.connecting) return;
        final id = _callId;
        if (id != null) unawaited(_repository.emitJoined(id));
        emit(state.copyWith(status: RealCallStatus.active));
        _ticker?.cancel();
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!isClosed) add(const _RealCallTick());
        });
        // Maintains for 60 s, then ends itself (same path as End, so a
        // call the server already ended meanwhile is left alone).
        _autoEndTimer?.cancel();
        _autoEndTimer = Timer(realCallDuration, () {
          if (!isClosed) add(const RealCallEndPressed());
        });
      case RealCallRemoteJoined(:final uid):
        ChatLog.log(ChatLog.agora, 'engine event: remote partner joined uid=$uid');
        emit(state.copyWith(remoteUid: uid));
      case RealCallRemoteLeft(:final uid):
        ChatLog.log(ChatLog.agora, 'engine event: remote partner left uid=$uid');
        // The server ends the call (call:ended); just drop the video.
        emit(state.copyWith(clearRemote: true));
      case RealCallEngineFailed(:final message):
        ChatLog.log(ChatLog.agora, 'engine event: FAILED - $message');
        final id = _callId;
        if (id != null) unawaited(_endOnServer(id));
        _finish(emit, AppStrings.realCallFailed);
    }
  }

  Future<void> _onEndPressed(
    RealCallEndPressed event,
    Emitter<RealCallState> emit,
  ) async {
    if (!state.isCallActive) return;
    final id = _callId;
    if (id == null) {
      // call:start is still waiting for its ack.
      _cancelRequested = true;
      return;
    }
    final seconds = state.seconds;
    final wasActive = state.status == RealCallStatus.active;
    await _endOnServer(id);
    if (emit.isDone || !state.isCallActive) return;
    _finish(
      emit,
      wasActive
          ? _endedMessage('hangup', seconds)
          : AppStrings.realCallCancelled,
    );
  }

  /// The call went unanswered for [noAnswerTimeout]: ends it quietly (no
  /// "call ended" message, no Continue Call dialog) so the fallback flow
  /// (already asking the video API) can show a video, or "The Host is Busy",
  /// in its place.
  Future<void> _onCancelSilently(
    RealCallCancelSilently event,
    Emitter<RealCallState> emit,
  ) async {
    if (!state.isCallActive) return;
    final id = _callId;
    if (id == null) {
      // call:start is still waiting for its ack.
      _cancelRequested = true;
      _cancelSilently = true;
      return;
    }
    await _endOnServer(id);
    if (emit.isDone || !state.isCallActive) return;
    _finish(emit, '', silent: true);
  }

  /// `call:end` must be sent even when the channel is left locally: it
  /// stops billing and tells the partner.
  Future<void> _endOnServer(String callId) async {
    try {
      await _repository.endCall(callId);
    } catch (e, stack) {
      ChatLog.failure('call:end failed', e, stack);
    }
  }

  Future<void> _onMuteToggled(
    RealCallMuteToggled event,
    Emitter<RealCallState> emit,
  ) async {
    final muted = !state.isMuted;
    emit(state.copyWith(isMuted: muted));
    await _engine.setMuted(muted);
  }

  static String _endedMessage(String reason, int seconds) {
    final m = '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return switch (reason) {
      'out_of_diamonds' => AppStrings.realCallOutOfDiamonds,
      'connection_lost' => AppStrings.realCallConnectionLost,
      _ => '${AppStrings.realCallEnded} · $m',
    };
  }

  /// Back to idle: media stopped, the screen closes. [message] is shown
  /// unless [silent] (the call went unanswered and a fallback video, or
  /// "The Host is Busy", is shown in its place instead).
  void _finish(
    Emitter<RealCallState> emit,
    String message, {
    bool silent = false,
  }) {
    _ticker?.cancel();
    _ticker = null;
    _autoEndTimer?.cancel();
    _autoEndTimer = null;
    _noAnswerTimer?.cancel();
    _noAnswerTimer = null;
    _callId = null;
    unawaited(_engine.leave());
    ChatLog.log('CALL_REAL', 'finished: ${silent ? 'fallback (no answer)' : message}');
    ChatLog.log(
      ChatLog.agora,
      'call finished: ${silent ? 'fallback (no answer)' : message}',
    );
    emit(
      silent
          ? const RealCallState()
          : RealCallState(endNotice: state.endNotice + 1, endMessage: message),
    );
  }

  /// No `call:accepted` within [noAnswerTimeout]: a notice fires so the
  /// fallback flow can ask the video API, while the connecting screen stays
  /// exactly as it is (nothing here changes it).
  void _onNoAnswerTimedOut(
    _RealCallNoAnswerTimedOut event,
    Emitter<RealCallState> emit,
  ) {
    if (state.status != RealCallStatus.starting &&
        state.status != RealCallStatus.ringing) {
      return;
    }
    emit(state.copyWith(noAnswerNotice: state.noAnswerNotice + 1));
  }

  @override
  Future<void> close() async {
    _ticker?.cancel();
    _autoEndTimer?.cancel();
    _noAnswerTimer?.cancel();
    for (final s in _subscriptions) {
      await s.cancel();
    }
    final id = _callId;
    // Leaving while a call is on: tell the server (it stops billing).
    if (id != null) unawaited(_endOnServer(id));
    // The engine is shared (owned by the app), so only leave the channel.
    await _engine.leave();
    return super.close();
  }
}
