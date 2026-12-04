import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/partner_videos_response.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/free_call_repository.dart';

part 'discover_video_call_event.dart';
part 'discover_video_call_state.dart';

/// Video calls started from a Discover card's video icon:
/// - every tap connects directly through Agora, with no `/videos` request:
///   the tapped partner's [ProfileModel.isReal] (already known from the
///   Discover list) decides at once whether this is a real (Agora) call;
/// - real, it sets the state's `realCall` and the real-call bloc takes
///   over (no free-call / diamonds dialogs: the server bills real calls);
/// - not real, "The Host is Busy" dialog shows instead, and the partner is
///   hidden with a fresh Discover list.
///
/// After a real call ends, the Continue Call dialog asks
/// `check-eligibility` for the same partner and offers "Spend Diamonds" /
/// "Buy Diamonds" / "Watch Ad" to reconnect; closing it any other way ends
/// nothing more.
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
    on<DiscoverVideoCallEnded>((_, _) {});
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

  int _busyNoticeId = 0;
  int _discoverRefreshNoticeId = 0;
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
    if (state.videoCall != null ||
        state.realCall != null ||
        state.pendingProfile != null ||
        state.checkingProfile != null ||
        state.continuePrompt != null ||
        (_isOtherCallActive?.call() ?? false)) {
      return;
    }
    final profile = event.profile;
    if (profile.isReal) {
      emit(state._copy(realCall: profile));
      return;
    }
    // Not a real (Agora) host behind this partner: "The Host is Busy",
    // then the partner is hidden with a fresh Discover list.
    emit(
      state._copy(
        busyNotice: ++_busyNoticeId,
        discoverRefreshNotice: _refreshNotice(),
      ),
    );
  }

  /// A partner is hidden from Discover when "The Host is Busy", with a
  /// fresh Discover list.
  int _refreshNotice() => ++_discoverRefreshNoticeId;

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

  /// [profile]'s real (Agora) call went unanswered for 10 s: shown as "The
  /// Host is Busy" at once (no video to fall back to), and the pending
  /// real call is cancelled quietly: no "call ended" message, no Continue
  /// Call dialog for it (the real call screen stays up until this
  /// resolves, so nothing about it changes meanwhile).
  void _onFallbackRequested(
    DiscoverVideoCallFallbackRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    final profile = event.profile;
    if (state.realCall?.id != profile.id) return;
    _suppressNextRealCallFinished = true;
    emit(
      state._copy(
        clearRealCall: true,
        busyNotice: ++_busyNoticeId,
        discoverRefreshNotice: _refreshNotice(),
        cancelRealCallNotice: ++_cancelRealCallNoticeId,
      ),
    );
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
