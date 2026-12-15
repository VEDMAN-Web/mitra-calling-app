import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/chat_log.dart';
import '../../../data/models/partner_videos_response.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/free_call_repository.dart';

part 'discover_video_call_event.dart';
part 'discover_video_call_state.dart';

/// Video calls started from a Discover card's video icon. The tapped
/// partner's [ProfileModel.isReal] and [ProfileModel.isOnCall] (from the
/// Discover list) decide what happens:
/// - real and free: the state's `realCall` is set and the real-call bloc
///   takes over (Agora; no `/videos` request). Unanswered for 10 s, the
///   fallback videos API is asked instead;
/// - real but on another call: the fallback videos API, no Agora;
/// - not real: the videos API, no Agora.
///
/// A playable video sets `videoCall` (the video call screen) and is reported
/// as watched once it actually plays. No playable video, a failed request or
/// a player that cannot open it shows the "Partner is Busy" dialog.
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
      (_, emit) => emit(state._copy(clearVideoCall: true, clearVideos: true)),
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

  int _busyNoticeId = 0;
  int _discoverRefreshNoticeId = 0;
  int _continueNoticeId = 0;
  int _cancelRealCallNoticeId = 0;

  /// Set right before a quiet (no message, no Continue dialog) real-call
  /// cancellation is requested of the real-call bloc, for the no-answer
  /// fallback: the finished event that follows must not open the Continue
  /// Call dialog (the fallback flow already decided what shows instead).
  bool _suppressNextRealCallFinished = false;

  /// Counts real calls, so a fallback answer that arrives after its call is
  /// gone never applies to a newer call with the same partner.
  int _realCallNumber = 0;

  /// The real call the fallback API was already asked for (once per call).
  int _fallbackAskedFor = 0;

  /// The playing video's URL exactly as the API sent it, for the "watched"
  /// report; null once reported.
  String? _unwatchedUrl;

  Future<void> _onRequested(
    DiscoverVideoCallRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) async {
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
    if (profile.isReal && !profile.isOnCall) {
      _realCallNumber++;
      emit(state._copy(realCall: profile));
      return;
    }
    // Set before the request, so taps arriving meanwhile see it.
    emit(state._copy(checkingProfile: profile));
    final videos = await _fetchVideos(profile.id, fallback: profile.isReal);
    if (emit.isDone || state.checkingProfile?.id != profile.id) return;
    _showVideoOrBusy(profile, videos, emit);
  }

  /// The partner's video response; null when the request failed.
  Future<PartnerVideosResponse?> _fetchVideos(
    String partnerId, {
    required bool fallback,
  }) async {
    final api = fallback ? 'fallback videos API' : 'videos API';
    ChatLog.fakeCall('$api request', partnerId: partnerId);
    try {
      final videos = fallback
          ? await _repository.getPartnerVideosFallback(partnerId)
          : await _repository.getPartnerVideos(partnerId);
      ChatLog.fakeCall(
        '$api response: flag=${videos.flag} '
        'hasVideo=${videos.callVideoUrl(0) != null}',
        partnerId: partnerId,
      );
      return videos;
    } catch (e) {
      ChatLog.fakeCall('$api FAILED: $e', partnerId: partnerId);
      debugPrint(
        '[CALL CHECK] ${fallback ? 'fallback ' : ''}videos '
        'partner=$partnerId failed: $e',
      );
      return null;
    }
  }

  /// Starts the video call when [videos] holds a playable video of
  /// [profile], else "Partner is Busy" with a fresh Discover list.
  void _showVideoOrBusy(
    ProfileModel profile,
    PartnerVideosResponse? videos,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    // A response for a different partner is never played.
    final ours =
        videos != null && (videos.id.isEmpty || videos.id == profile.id);
    if (!ours || videos.callVideoUrl(0) == null) {
      emit(
        state._copy(
          clearChecking: true,
          clearRealCall: true,
          busyNotice: ++_busyNoticeId,
          discoverRefreshNotice: _refreshNotice(),
        ),
      );
      return;
    }
    _unwatchedUrl = videos.video ?? videos.videos.first;
    ChatLog.fakeCall(
      'video URL received: ${videos.callVideoUrl(0)}',
      partnerId: profile.id,
    );
    emit(
      state._copy(
        videoCall: profile,
        videos: videos,
        clearChecking: true,
        clearRealCall: true,
      ),
    );
  }

  /// The video is really playing: tell the server, in the background.
  /// Playback never waits for this request and its errors are ignored.
  void _onPlaybackStarted(
    DiscoverVideoCallPlaybackStarted event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    final partnerId = state.videoCall?.id;
    final url = _unwatchedUrl;
    if (partnerId == null || url == null) return;
    _unwatchedUrl = null;
    ChatLog.fakeCall('video playback started', partnerId: partnerId);
    unawaited(
      Future.sync(() => _repository.markVideoWatched(partnerId, url))
          .catchError((Object e) {
            debugPrint('[CALL CHECK] watched partner=$partnerId failed: $e');
          }),
    );
  }

  /// The player could not open the video: same as having none.
  void _onPlaybackFailed(
    DiscoverVideoCallPlaybackFailed event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    if (state.videoCall == null) return;
    ChatLog.fakeCall('video playback FAILED', partnerId: state.videoCall!.id);
    emit(
      state._copy(
        clearVideoCall: true,
        clearVideos: true,
        busyNotice: ++_busyNoticeId,
        discoverRefreshNotice: _refreshNotice(),
      ),
    );
  }

  /// A partner is hidden from Discover when "Partner is Busy", with a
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

  /// [profile]'s real (Agora) call went unanswered for 10 s: the fallback
  /// videos API is asked, once. Its video (or "Partner is Busy") replaces
  /// the pending real call, which is cancelled quietly: no "call ended"
  /// message and no Continue Call dialog. The real call screen stays up
  /// while the request runs; if the call is closed meanwhile (End), the
  /// answer is dropped.
  Future<void> _onFallbackRequested(
    DiscoverVideoCallFallbackRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) async {
    final profile = event.profile;
    final call = _realCallNumber;
    if (state.realCall?.id != profile.id || _fallbackAskedFor == call) return;
    _fallbackAskedFor = call;
    final videos = await _fetchVideos(profile.id, fallback: true);
    if (emit.isDone ||
        call != _realCallNumber ||
        state.realCall?.id != profile.id) {
      return;
    }
    _suppressNextRealCallFinished = true;
    _showVideoOrBusy(profile, videos, emit);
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
    _realCallNumber++;
    emit(state._copy(clearContinuePrompt: true, realCall: profile));
  }
}
