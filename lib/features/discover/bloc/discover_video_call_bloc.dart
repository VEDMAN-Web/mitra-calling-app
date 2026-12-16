import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/chat_log.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/free_call_repository.dart';

part 'discover_video_call_event.dart';
part 'discover_video_call_state.dart';

/// Video calls started from a Discover card's video icon. The tapped
/// partner's [ProfileModel.isReal] and [ProfileModel.isOnCall] (from the
/// Discover list) decide what happens:
/// - real and free: the state's `realCall` is set and the real-call bloc
///   takes over. Unanswered for 10 s, declined or hung up while ringing, the
///   fallback video call takes its place;
/// - not real, or real but on another call: the fallback video call at once.
///
/// The fallback video call sets `videoCall` (the video call screen), whose
/// only video is the Agora stream of the backend's publisher: no video URL is
/// requested or played. A stream that never starts shows a connection error.
///
/// After a real (Agora) call ends, the Continue Call dialog asks
/// `check-eligibility` for the same partner and offers "Spend Diamonds" /
/// "Buy Diamonds" / "Watch Ad" to reconnect.
///
/// The automatic incoming calls have their own bloc and are not affected.
class DiscoverVideoCallBloc
    extends Bloc<DiscoverVideoCallEvent, DiscoverVideoCallState> {
  DiscoverVideoCallBloc({
    required DiscoverRepository repository,
    required FreeCallRepository freeCall,
    bool Function()? isOtherCallActive,
  }) : _isOtherCallActive = isOtherCallActive,
       _repository = repository,
       super(const DiscoverVideoCallState()) {
    on<DiscoverVideoCallRequested>(_onRequested);
    on<DiscoverVideoCallAdWatched>((_, _) {});
    on<DiscoverVideoCallDialogDismissed>((_, _) {});
    on<DiscoverVideoCallEnded>(
      (_, emit) => emit(state._copy(clearVideoCall: true)),
    );
    on<DiscoverVideoCallPlaybackStarted>(_onPlaybackStarted);
    on<DiscoverVideoCallPlaybackFailed>(_onPlaybackFailed);
    on<DiscoverVideoCallDurationShown>((_, _) {});
    on<DiscoverRealCallFinished>((_, emit) => _onRealCallFinished(emit));
    on<DiscoverVideoCallFallbackRequested>(_onFallbackRequested);
    on<DiscoverVideoCallContinueRequested>(_onContinueRequested);
    on<DiscoverVideoCallContinueDismissed>(
      (_, emit) => emit(state._copy(clearContinuePrompt: true)),
    );
  }

  final DiscoverRepository _repository;

  /// Whether an incoming call is ringing, on screen or waiting in its
  /// dialog: a tap meanwhile starts nothing.
  final bool Function()? _isOtherCallActive;

  int _connectionErrorNoticeId = 0;
  int _continueNoticeId = 0;
  int _cancelRealCallNoticeId = 0;

  /// Set right before a quiet (no message, no Continue dialog) real-call
  /// cancellation is requested of the real-call bloc, for the no-answer
  /// fallback: the finished event that follows must not open the Continue
  /// Call dialog (the fallback flow already decided what shows instead).
  bool _suppressNextRealCallFinished = false;

  void _onRequested(
    DiscoverVideoCallRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    // A call is on, the dialog is waiting, or a tap is being checked:
    // ignore (double taps, or another card tapped meanwhile).
    if (state.isCallActive || (_isOtherCallActive?.call() ?? false)) return;
    final profile = event.profile;
    if (profile.isReal && !profile.isOnCall) {
      emit(state._copy(realCall: profile));
      return;
    }
    ChatLog.fakeCall('fallback video call', partnerId: profile.id);
    emit(state._copy(videoCall: profile));
  }

  /// The publisher's video is showing on the video call screen.
  void _onPlaybackStarted(
    DiscoverVideoCallPlaybackStarted event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    final partnerId = state.videoCall?.id;
    if (partnerId != null) {
      ChatLog.fakeCall('stream started', partnerId: partnerId);
    }
  }

  /// The stream never started: close the screen and say the call could not
  /// connect.
  void _onPlaybackFailed(
    DiscoverVideoCallPlaybackFailed event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    if (state.videoCall == null) return;
    ChatLog.fakeCall('stream FAILED', partnerId: state.videoCall!.id);
    emit(
      state._copy(
        clearVideoCall: true,
        connectionErrorNotice: ++_connectionErrorNoticeId,
      ),
    );
  }

  /// A real (Agora) call ended: the Continue Call dialog offers to watch an
  /// ad and reconnect the same partner (already known to be real). Skipped
  /// when the call was instead cancelled quietly because it went unanswered
  /// (the no-answer fallback already decided what shows next).
  Future<void> _onRealCallFinished(Emitter<DiscoverVideoCallState> emit) async {
    if (_suppressNextRealCallFinished) {
      _suppressNextRealCallFinished = false;
      emit(state._copy(clearRealCall: true));
      return;
    }
    final profile = state.realCall;
    if (profile == null) {
      emit(state._copy(clearRealCall: true));
      return;
    }
    emit(state._copy(clearRealCall: true, checkingProfile: profile));
    await _promptContinue(profile, emit);
  }

  /// Asks `check-eligibility` for [profile] (fail-safe: a failed request
  /// counts as not enough diamonds) and then opens the Continue Call
  /// dialog with that answer. [profile] is held in [checkingProfile]
  /// meanwhile, so nothing else may start in between.
  Future<void> _promptContinue(
    ProfileModel profile,
    Emitter<DiscoverVideoCallState> emit,
  ) async {
    bool hasEnough;
    try {
      final result = await _repository.checkCallEligibility(profile.id);
      hasEnough = result.hasEnoughDiamonds;
    } catch (e) {
      debugPrint('[CALL CHECK] eligibility partner=${profile.id} failed: $e');
      hasEnough = false;
    }
    if (emit.isDone || state.checkingProfile?.id != profile.id) return;
    emit(
      state._copy(
        clearChecking: true,
        continuePrompt: profile,
        continueNotice: ++_continueNoticeId,
        hasEnoughDiamonds: hasEnough,
      ),
    );
  }

  /// [profile]'s real (Agora) call went unanswered: the fallback video call
  /// replaces it, and the real call is cancelled quietly: no "call ended"
  /// message and no Continue Call dialog.
  void _onFallbackRequested(
    DiscoverVideoCallFallbackRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    final profile = event.profile;
    if (state.realCall?.id != profile.id) return;
    _suppressNextRealCallFinished = true;
    ChatLog.fakeCall('fallback video call', partnerId: profile.id);
    emit(state._copy(videoCall: profile, clearRealCall: true));
    emit(state._copy(cancelRealCallNotice: ++_cancelRealCallNoticeId));
  }

  /// "Watch Ad to Continue": reconnects
  /// [DiscoverVideoCallState.continuePrompt] directly through Agora (it was
  /// already known to be a real partner).
  void _onContinueRequested(
    DiscoverVideoCallContinueRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    final profile = state.continuePrompt;
    if (profile == null) return;
    emit(state._copy(clearContinuePrompt: true, realCall: profile));
  }
}
