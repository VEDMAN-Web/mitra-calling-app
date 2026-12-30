import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/chat_log.dart';
import '../../../data/models/call_token.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/free_call_repository.dart';

part 'discover_video_call_event.dart';
part 'discover_video_call_state.dart';

/// Video calls started from a Discover card's video icon or Profile Details:
///
/// 1. Check balance: `POST /api/calls/check-eligibility { partnerId }`.
///    - Insufficient diamonds -> opens the Diamonds / Buy Diamonds dialog.
///    - Eligible -> emits `realCall` so [RealCallBloc] emits `call:start`.
/// 2. If `call:missed` arrives (Case 4) or `call:start` returned
///    `"Partner is busy"` and 10 s wait completes (Case 5):
///    calls `POST /api/calls/agora-token { partnerId }`.
///    - Success -> opens [VideoCallScreen] with the returned [CallToken].
///    - 404 `"No unwatched videos remaining"` -> shows "Partner is Busy"
///      dialog and archives the partner profile + refreshes Discover.
/// 3. When a [VideoCallScreen] call ends whose token had
///    `allVideosWatched == true` -> archives the partner profile + refreshes
///    Discover (`GET /api/discover`).
class DiscoverVideoCallBloc
    extends Bloc<DiscoverVideoCallEvent, DiscoverVideoCallState> {
  DiscoverVideoCallBloc({
    required DiscoverRepository repository,
    required FreeCallRepository freeCall,
    bool Function()? isOtherCallActive,
    String? Function()? userId,
  }) : _isOtherCallActive = isOtherCallActive,
       _repository = repository,
       _freeCall = freeCall,
       _userId = userId,
       super(const DiscoverVideoCallState()) {
    on<DiscoverVideoCallRequested>(_onRequested);
    on<DiscoverRecordedCallAccepted>(_onRecordedCallAccepted);
    on<DiscoverVideoCallAdWatched>((_, _) {});
    on<DiscoverVideoCallDialogDismissed>((_, _) {});
    on<DiscoverVideoCallEnded>(_onVideoCallEnded);
    on<DiscoverVideoCallPlaybackStarted>(_onPlaybackStarted);
    on<DiscoverVideoCallPlaybackFailed>(_onPlaybackFailed);
    on<DiscoverVideoCallDurationShown>((_, _) {});
    on<DiscoverRealCallFinished>(
      (event, emit) => _onRealCallFinished(event, emit),
    );
    on<DiscoverVideoCallFallbackRequested>(_onFallbackRequested);
    on<DiscoverVideoCallContinueRequested>(_onContinueRequested);
    on<DiscoverVideoCallContinueDismissed>(
      (_, emit) => emit(state._copy(clearContinuePrompt: true)),
    );
  }

  final DiscoverRepository _repository;
  final FreeCallRepository _freeCall;
  final String? Function()? _userId;

  /// Whether an incoming call is ringing, on screen or waiting in its
  /// dialog: a tap meanwhile starts nothing.
  final bool Function()? _isOtherCallActive;

  int _accessNoticeId = 0;
  int _connectionErrorNoticeId = 0;
  int _continueNoticeId = 0;
  int _cancelRealCallNoticeId = 0;
  int _busyNoticeId = 0;
  int _archiveNoticeId = 0;

  /// Set right before a quiet (no message, no Continue dialog) real-call
  /// cancellation is requested of the real-call bloc, for the no-answer
  /// fallback: the finished event that follows must not open the Continue
  /// Call dialog (the fallback flow already decided what shows instead).
  bool _suppressNextRealCallFinished = false;

  Future<void> _onRequested(
    DiscoverVideoCallRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) async {
    // A call is on, the dialog is waiting, or a tap is being checked:
    // ignore (double taps, or another card tapped meanwhile).
    if (state.isCallActive || (_isOtherCallActive?.call() ?? false)) return;
    final profile = event.profile;

    // Newly registered user's first video call: bypass eligibility check and
    // run as a free call; consumed once connected.
    if (_freeCall.hasAvailableFreeCall) {
      emit(
        state._copy(
          clearChecking: true,
          realCall: profile,
          isFreeCall: true,
        ),
      );
      return;
    }

    // Step 1: Check balance via POST /api/calls/check-eligibility { partnerId }.
    emit(state._copy(checkingProfile: profile, isFreeCall: false));
    try {
      final result = await _repository.checkCallEligibility(profile.id);
      if (emit.isDone || state.checkingProfile?.id != profile.id) return;
      if (!result.hasEnoughDiamonds) {
        emit(
          state._copy(
            clearChecking: true,
            accessNotice: ++_accessNoticeId,
            hasEnoughDiamonds: false,
            requiredDiamonds: result.requiredDiamonds ?? profile.callDiamonds,
          ),
        );
        return;
      }
      // Step 2: Eligible -> hand off to RealCallBloc to emit `call:start`.
      // If check-eligibility also reports freeCallAvailable == true (e.g. fresh
      // install before local prefs synced), mark this call as a free trial.
      if (result.freeCallAvailable) {
        unawaited(
          _freeCall.syncWithServer(
            freeCallAvailable: true,
            userId: _userId?.call(),
            isGuest: false,
          ),
        );
      }
      emit(
        state._copy(
          clearChecking: true,
          realCall: profile,
          isFreeCall: result.freeCallAvailable,
        ),
      );
    } catch (e, stack) {
      ChatLog.failure('check-eligibility failed', e, stack);
      if (emit.isDone || state.checkingProfile?.id != profile.id) return;
      emit(
        state._copy(
          clearChecking: true,
          connectionErrorNotice: ++_connectionErrorNoticeId,
        ),
      );
    }
  }

  /// Accepts an automatic incoming recorded-video call: opens
  /// [VideoCallScreen] directly, preserving the existing recorded-call flow.
  void _onRecordedCallAccepted(
    DiscoverRecordedCallAccepted event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    if (state.isCallActive || (_isOtherCallActive?.call() ?? false)) return;
    _freeCall.callStarting();
    ChatLog.fakeCall(
      'recorded incoming call accepted',
      partnerId: event.profile.id,
    );
    emit(
      state._copy(
        videoCall: event.profile,
        isAutomaticRecordedCall: true,
        isFreeCall: event.isFreeCall,
      ),
    );
  }

  /// The partner's video is showing on the video call screen.
  void _onPlaybackStarted(
    DiscoverVideoCallPlaybackStarted event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    final partnerId = state.videoCall?.id;
    if (partnerId != null) {
      ChatLog.fakeCall('stream started', partnerId: partnerId);
    }
    if (state.isFreeCall) {
      unawaited(_freeCall.markFreeCallUsed(userId: _userId?.call()));
    }
  }

  /// The stream never started: close the screen and say the call could not
  /// connect (or show Partner is Busy & archive if 404 no unwatched videos).
  void _onPlaybackFailed(
    DiscoverVideoCallPlaybackFailed event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    final profile = state.videoCall;
    if (profile == null) return;
    ChatLog.fakeCall('stream FAILED', partnerId: profile.id);
    if (event.insufficientDiamonds) {
      if (state.isFreeCall) {
        emit(
          state._copy(
            clearVideoCall: true,
            isFreeCall: false,
            connectionErrorNotice: ++_connectionErrorNoticeId,
            clearConnectionErrorMessage: true,
          ),
        );
        return;
      }
      emit(
        state._copy(
          clearVideoCall: true,
          isFreeCall: false,
          accessNotice: ++_accessNoticeId,
          hasEnoughDiamonds: false,
          requiredDiamonds: state.videoCall?.callDiamonds,
        ),
      );
      return;
    }
    if (event.noUnwatchedVideos) {
      emit(
        state._copy(
          clearVideoCall: true,
          isFreeCall: false,
          busyPrompt: profile,
          busyNotice: ++_busyNoticeId,
          archiveProfile: profile,
          archiveNotice: ++_archiveNoticeId,
        ),
      );
      return;
    }
    final msg = event.errorMessage?.trim();
    emit(
      state._copy(
        clearVideoCall: true,
        isFreeCall: false,
        connectionErrorNotice: ++_connectionErrorNoticeId,
        connectionErrorMessage: (msg != null && msg.isNotEmpty) ? msg : null,
        clearConnectionErrorMessage: msg == null || msg.isEmpty,
      ),
    );
  }

  /// The fallback video call screen closed: if `allVideosWatched == true` was
  /// returned by `POST /api/calls/agora-token`, move the partner to Archive
  /// and refresh the Discover list (`GET /api/discover`).
  void _onVideoCallEnded(
    DiscoverVideoCallEnded event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    final profile = state.videoCall;
    if (profile == null) return;
    final allWatched =
        event.allVideosWatched ||
        state.videoCallToken?.allVideosWatched == true;
    if (allWatched) {
      emit(
        state._copy(
          clearVideoCall: true,
          isFreeCall: false,
          archiveProfile: profile,
          archiveNotice: ++_archiveNoticeId,
        ),
      );
    } else {
      emit(state._copy(clearVideoCall: true, isFreeCall: false));
    }
  }

  /// A real (Agora) call ended: the Continue Call dialog offers to recharge
  /// or spend diamonds to reconnect, ONLY if the call actually connected
  /// (`wasActive == true`) and was not superseded by a fallback/dialog.
  Future<void> _onRealCallFinished(
    DiscoverRealCallFinished event,
    Emitter<DiscoverVideoCallState> emit,
  ) async {
    if (_suppressNextRealCallFinished) {
      _suppressNextRealCallFinished = false;
      emit(state._copy(clearRealCall: true));
      return;
    }
    final profile = state.realCall;
    if (profile == null || !event.wasActive) {
      emit(state._copy(clearRealCall: true, isFreeCall: false));
      return;
    }
    emit(
      state._copy(
        clearRealCall: true,
        isFreeCall: false,
        checkingProfile: profile,
      ),
    );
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
    int? requiredDiamonds = profile.callDiamonds;
    try {
      final result = await _repository.checkCallEligibility(profile.id);
      hasEnough = result.hasEnoughDiamonds;
      requiredDiamonds = result.requiredDiamonds ?? profile.callDiamonds;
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
        requiredDiamonds: requiredDiamonds,
      ),
    );
  }

  /// Case 4 (`call:missed`) or Case 5 (`Partner is busy` after 10 s):
  /// immediately calls `POST /api/calls/agora-token { partnerId }`.
  /// - 200: opens [VideoCallScreen] with the returned [CallToken] and
  ///   cancels the ringing real call quietly.
  /// - 404 `"No unwatched videos remaining"`: closes calling screen, shows
  ///   "Partner is Busy" dialog, and moves partner profile to Archive.
  Future<void> _onFallbackRequested(
    DiscoverVideoCallFallbackRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) async {
    final profile = event.profile;
    if (state.realCall?.id != profile.id) return;
    emit(state._copy(checkingProfile: profile));
    try {
      final token = await _repository.getCallToken(
        profile.id,
        initiatedBy: CallerRole.user,
      );
      if (emit.isDone) return;
      // The user closed/ended the ringing screen while agora-token was in
      // flight: stop the started publisher and abort opening the video call.
      if (state.realCall?.id != profile.id) {
        if (token.callId != null) {
          ChatLog.fakeCall(
            'calling stopPublisher from DiscoverVideoCallBloc._onFallbackRequested '
            '(realCall=${state.realCall?.id} != ${profile.id})',
            partnerId: profile.id,
            channel: token.channel,
          );
          unawaited(
            _repository.stopPublisher(token.callId!).catchError((_) {}),
          );
        }
        emit(state._copy(clearChecking: true));
        return;
      }
      _suppressNextRealCallFinished = true;
      ChatLog.fakeCall('fallback video call', partnerId: profile.id);
      emit(
        state._copy(
          clearChecking: true,
          clearRealCall: true,
          videoCall: profile,
          videoCallToken: token,
          isFreeCall: state.isFreeCall || token.isFreeTrial,
        ),
      );
      emit(
        state._copy(
          cancelRealCallNotice: ++_cancelRealCallNoticeId,
          cancelRealCallUpgraded: true,
        ),
      );
    } catch (e, stack) {
      ChatLog.failure('agora-token fallback failed', e, stack);
      if (emit.isDone) return;
      if (state.realCall?.id != profile.id) {
        emit(state._copy(clearChecking: true));
        return;
      }
      _suppressNextRealCallFinished = true;
      if (e is ApiException && e.statusCode == 402) {
        if (state.isFreeCall) {
          emit(
            state._copy(
              clearChecking: true,
              clearRealCall: true,
              isFreeCall: false,
              connectionErrorNotice: ++_connectionErrorNoticeId,
              clearConnectionErrorMessage: true,
            ),
          );
        } else {
          emit(
            state._copy(
              clearChecking: true,
              clearRealCall: true,
              accessNotice: ++_accessNoticeId,
              hasEnoughDiamonds: false,
              requiredDiamonds: event.profile.callDiamonds,
            ),
          );
        }
      } else {
        final lower = e is ApiException ? e.message.toLowerCase() : '';
        final isNoVideos =
            e is ApiException &&
            (lower.contains('no unwatched videos') ||
                lower.contains('no video available') ||
                lower.contains('no videos available') ||
                (e.statusCode == 404 && !lower.contains('not found')));
        final isNotFound =
            e is ApiException &&
            e.statusCode == 404 &&
            lower.contains('not found');
        if (isNoVideos) {
          emit(
            state._copy(
              clearChecking: true,
              clearRealCall: true,
              isFreeCall: false,
              busyPrompt: profile,
              busyNotice: ++_busyNoticeId,
              archiveProfile: profile,
              archiveNotice: ++_archiveNoticeId,
            ),
          );
        } else if (isNotFound) {
          final msg = e.message.trim();
          emit(
            state._copy(
              clearChecking: true,
              clearRealCall: true,
              isFreeCall: false,
              connectionErrorNotice: ++_connectionErrorNoticeId,
              connectionErrorMessage: msg.isNotEmpty ? msg : null,
              clearConnectionErrorMessage: msg.isEmpty,
              archiveProfile: profile,
              archiveNotice: ++_archiveNoticeId,
            ),
          );
        } else {
          final msg = e is ApiException ? e.message.trim() : null;
          emit(
            state._copy(
              clearChecking: true,
              clearRealCall: true,
              isFreeCall: false,
              connectionErrorNotice: ++_connectionErrorNoticeId,
              connectionErrorMessage: (msg != null && msg.isNotEmpty)
                  ? msg
                  : null,
              clearConnectionErrorMessage: msg == null || msg.isEmpty,
            ),
          );
        }
      }
      emit(
        state._copy(
          cancelRealCallNotice: ++_cancelRealCallNoticeId,
          cancelRealCallUpgraded: false,
        ),
      );
    }
  }

  /// "Spend Diamonds & Continue" / "Watch Ad to Continue": reconnects
  /// [DiscoverVideoCallState.continuePrompt] through `call:start`.
  void _onContinueRequested(
    DiscoverVideoCallContinueRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    final profile = state.continuePrompt;
    if (profile == null) return;
    emit(state._copy(clearContinuePrompt: true, realCall: profile));
  }
}
