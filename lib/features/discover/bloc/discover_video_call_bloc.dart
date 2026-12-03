import 'dart:async';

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
/// - every tap first fetches that partner's videos
///   (`GET /api/discover/{partnerId}/videos`, never cached); no playable
///   video (or a failed request) shows "The Host is Busy" dialog instead;
/// - the first one after install is free (saved on the device);
/// - after that every tap shows the "Diamonds Ran Out" dialog, and
///   "Watch Ad" (no real ad yet, treated as watched) connects the call with
///   the partner that was tapped;
/// - the call screen loads that partner's video itself
///   (`GET /api/discover/{partnerId}/videos`, one screen per partner), ends
///   after [callDuration] or on End, and the outcome goes to the call-log
///   API like an incoming call's.
///
/// When the API answers `flag: "real"` (a VIP partner who is online and
/// free) the state's `realCall` is set instead and the real-call bloc takes
/// over (no free-call / diamonds dialogs: the server bills real calls).
///
/// The automatic incoming calls have their own bloc and are not affected.
class DiscoverVideoCallBloc
    extends Bloc<DiscoverVideoCallEvent, DiscoverVideoCallState> {
  DiscoverVideoCallBloc({
    required DiscoverRepository repository,
    required FreeCallRepository freeCall,
    this.callDuration = const Duration(seconds: 30),
    bool Function()? isOtherCallActive,
    bool Function()? isVipUnlocked,
  }) : _isOtherCallActive = isOtherCallActive,
       _isVipUnlocked = isVipUnlocked,
       _repository = repository,
       _freeCall = freeCall,
       super(const DiscoverVideoCallState()) {
    on<DiscoverVideoCallRequested>(_onRequested);
    on<DiscoverVideoCallAdWatched>(_onAdWatched);
    on<DiscoverVideoCallDialogDismissed>(_onDialogDismissed);
    on<DiscoverVideoCallEnded>((_, emit) => _finish(emit));
    on<_DiscoverVideoCallTimedOut>((_, emit) => _finish(emit));
    on<DiscoverVideoCallDurationShown>(_onDurationShown);
    on<DiscoverRealCallFinished>((_, emit) => _onRealCallFinished(emit));
    on<DiscoverVideoCallFallbackRequested>(_onFallbackRequested);
    on<DiscoverVideoCallContinueRequested>(_onContinueRequested);
    on<DiscoverVideoCallContinueDismissed>(
      (_, emit) => emit(state._copy(clearContinuePrompt: true)),
    );
    on<_DiscoverVideoCallLogged>(
      (_, emit) => emit(state._copy(callLogNotice: ++_callLogNoticeId)),
    );
  }

  /// How long a call lasts before it ends by itself when the videos API
  /// sends no `index` (the older response shape).
  final Duration callDuration;

  /// Call `index` 0 -> 30 s, 1 and 2 -> 60 s, same as the automatic
  /// incoming calls: the server's own `video.index` on the videos response
  /// says which of these a given call is.
  static const List<Duration> videoCallDurations = [
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 60),
  ];

  final DiscoverRepository _repository;
  final FreeCallRepository _freeCall;

  /// Whether an incoming call is ringing, on screen or waiting in its
  /// dialog: a tap meanwhile starts nothing.
  final bool Function()? _isOtherCallActive;

  /// Whether `/users/me` confirmed VIP access. Null (tests): no check.
  final bool Function()? _isVipUnlocked;

  int _vipLockedNoticeId = 0;

  int _accessNoticeId = 0;
  int _busyNoticeId = 0;
  int _discoverRefreshNoticeId = 0;
  int _callLogNoticeId = 0;
  int _continueNoticeId = 0;
  int _cancelRealCallNoticeId = 0;

  /// Set right before a quiet (no message, no Continue dialog) real-call
  /// cancellation is requested of the real-call bloc, for the no-answer
  /// fallback: the finished event that follows must not open the Continue
  /// Call dialog (the fallback flow already decided what shows instead).
  bool _suppressNextRealCallFinished = false;

  /// The duration the call screen shows, for the call log.
  int _shownSeconds = 0;
  Timer? _timer;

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
    // A VIP partner cannot be called (from any screen) until the latest
    // /users/me answer says VIP is unlocked.
    if (profile.isVip && !(_isVipUnlocked?.call() ?? true)) {
      emit(state._copy(vipLockedNotice: ++_vipLockedNoticeId));
      return;
    }
    // Set before the request, so taps arriving meanwhile see it.
    emit(state._copy(checkingProfile: profile));
    PartnerVideosResponse? videos;
    try {
      videos = await _repository.getPartnerVideos(profile.id);
    } catch (e) {
      debugPrint('[CALL CHECK] outgoing partner=${profile.id} failed: $e');
      videos = null;
    }
    if (emit.isDone) return;
    // The three answers of the videos API:
    //  - flag `real`, no video: a real (Agora) call, started by Home;
    //  - flag `video` with a URL: the video call below (unchanged);
    //  - flag `video` without a URL (or a failed request): Host Busy.
    if (videos != null &&
        videos.isRealCall &&
        (videos.id.isEmpty || videos.id == profile.id)) {
      debugPrint('[CALL CHECK] outgoing partner=${profile.id} -> real call');
      emit(state._copy(clearChecking: true, realCall: profile));
      return;
    }
    if (videos == null || !_hasPlayableVideo(videos, profile.id)) {
      // "The Host is Busy". An Exclusive partner is then hidden with a
      // fresh Discover list; a VIP partner stays visible (never hidden for
      // being busy).
      emit(
        state._copy(
          clearChecking: true,
          busyNotice: ++_busyNoticeId,
          discoverRefreshNotice: _refreshNoticeFor(profile),
        ),
      );
      return;
    }
    if (!_freeCall.isFreeCallUsed) {
      // The app's one free first call: no dialog. The cached flag flips at
      // once; the disk write runs in the background.
      unawaited(_freeCall.markFreeCallUsed());
      _start(profile, videos, emit, isFreeCall: true);
      return;
    }
    emit(
      state._copy(
        clearChecking: true,
        pendingProfile: profile,
        videos: videos,
        accessNotice: ++_accessNoticeId,
      ),
    );
  }

  /// A VIP partner stays visible in Discover when "The Host is Busy" (never
  /// hidden for being busy); only an Exclusive partner is hidden, with a
  /// fresh Discover list.
  int? _refreshNoticeFor(ProfileModel profile) =>
      profile.isVip ? null : ++_discoverRefreshNoticeId;

  /// A video URL the player can stream, sent for this very partner (the
  /// same checks the call screen applies before playing).
  static bool _hasPlayableVideo(PartnerVideosResponse r, String partnerId) {
    final otherPartner = r.id.isNotEmpty && r.id != partnerId;
    final url = otherPartner ? null : r.callVideoUrl(0);
    if (kDebugMode) {
      debugPrint(
        '[CALL CHECK] outgoing partner=$partnerId response: _id=${r.id} '
        'video=${r.video} videos=${r.videos} -> playable URL: '
        '${url ?? '(none)'}${otherPartner ? ' (another partner)' : ''}',
      );
    }
    return url != null;
  }

  /// "Watch Ad": the waiting partner's call connects.
  void _onAdWatched(
    DiscoverVideoCallAdWatched event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    final profile = state.pendingProfile;
    final videos = state.videos;
    if (profile == null || videos == null) return;
    _start(profile, videos, emit);
  }

  /// The dialog closed without the ad: nothing connects.
  void _onDialogDismissed(
    DiscoverVideoCallDialogDismissed event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    if (state.pendingProfile == null) return;
    emit(state._copy(clearPending: true, clearVideos: true));
  }

  /// The call's `index` (0, 1 or 2) decides how long it lasts (30 s, 60 s,
  /// 60 s); an older response with no `index` falls back to [callDuration].
  Duration _durationFor(PartnerVideosResponse videos) {
    final index = videos.index;
    if (index == null) return callDuration;
    return videoCallDurations[index.clamp(0, videoCallDurations.length - 1)];
  }

  void _start(
    ProfileModel profile,
    PartnerVideosResponse videos,
    Emitter<DiscoverVideoCallState> emit, {
    bool isFreeCall = false,
  }) {
    _timer?.cancel();
    _shownSeconds = 0;
    final duration = _durationFor(videos);
    emit(
      state._copy(
        videoCall: profile,
        videos: videos,
        videoDuration: duration,
        isFreeCall: isFreeCall,
        clearPending: true,
        clearChecking: true,
        clearRealCall: true,
      ),
    );
    _timer = Timer(duration, () {
      if (!isClosed) add(const _DiscoverVideoCallTimedOut());
    });
  }

  /// The call is over (time is up, or End): logged with the duration the
  /// screen showed, then the screen closes. Before its last index (2), the
  /// Continue Call dialog offers to watch an ad and carry on with the same
  /// partner; at index 2 (or an older response with no index) "The Host is
  /// Busy" shows instead, same as a fresh tap with no video.
  Future<void> _finish(Emitter<DiscoverVideoCallState> emit) async {
    final profile = state.videoCall;
    if (profile == null) return;
    _timer?.cancel();
    _logCall(profile.id, _shownSeconds);
    _shownSeconds = 0;
    final index = state.videos?.index;
    final atLastIndex =
        index == null || index >= videoCallDurations.length - 1;
    if (atLastIndex) {
      emit(
        state._copy(
          clearVideoCall: true,
          clearVideos: true,
          isFreeCall: false,
          busyNotice: ++_busyNoticeId,
          discoverRefreshNotice: _refreshNoticeFor(profile),
        ),
      );
      return;
    }
    emit(
      state._copy(
        clearVideoCall: true,
        clearVideos: true,
        isFreeCall: false,
        checkingProfile: profile,
      ),
    );
    await _promptContinue(profile, emit);
  }

  /// A real (Agora) call ended: the Continue Call dialog offers to watch an
  /// ad and call the videos API again for the same partner (Condition C:
  /// the fresh response decides what happens next, never assumed). Skipped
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

  /// [profile]'s real (Agora) call went unanswered for 10 s: the videos API
  /// is asked again, this time with the fallback endpoint (ignores VIP /
  /// online / real-call logic, always the partner's next unwatched video).
  /// A playable video plays (the call's `index` decides its duration, same
  /// as any other video call); none means "The Host is Busy" (a VIP partner
  /// stays visible; Condition from Section 5). Either way the pending real
  /// call is then cancelled quietly: no "call ended" message, no Continue
  /// Call dialog for it (the real call screen stays up until this resolves,
  /// so nothing about it changes meanwhile).
  Future<void> _onFallbackRequested(
    DiscoverVideoCallFallbackRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) async {
    final profile = event.profile;
    if (state.realCall?.id != profile.id) return;
    PartnerVideosResponse? videos;
    try {
      videos = await _repository.getPartnerVideosFallback(profile.id);
    } catch (e) {
      debugPrint('[CALL CHECK] fallback partner=${profile.id} failed: $e');
      videos = null;
    }
    if (emit.isDone || state.realCall?.id != profile.id) return;
    _suppressNextRealCallFinished = true;
    if (videos == null || !_hasPlayableVideo(videos, profile.id)) {
      emit(
        state._copy(
          clearRealCall: true,
          busyNotice: ++_busyNoticeId,
          discoverRefreshNotice: _refreshNoticeFor(profile),
          cancelRealCallNotice: ++_cancelRealCallNoticeId,
        ),
      );
      return;
    }
    _start(profile, videos, emit);
    emit(state._copy(cancelRealCallNotice: ++_cancelRealCallNoticeId));
  }

  /// "Watch Ad to Continue": fetches [DiscoverVideoCallState.continuePrompt]'s
  /// videos again and follows the fresh response, exactly like a first tap
  /// (real call, playable video, or "The Host is Busy").
  Future<void> _onContinueRequested(
    DiscoverVideoCallContinueRequested event,
    Emitter<DiscoverVideoCallState> emit,
  ) async {
    final profile = state.continuePrompt;
    if (profile == null) return;
    emit(state._copy(clearContinuePrompt: true));
    PartnerVideosResponse? videos;
    try {
      videos = await _repository.getPartnerVideos(profile.id);
    } catch (e) {
      debugPrint('[CALL CHECK] continue partner=${profile.id} failed: $e');
      videos = null;
    }
    if (emit.isDone) return;
    if (videos != null &&
        videos.isRealCall &&
        (videos.id.isEmpty || videos.id == profile.id)) {
      emit(state._copy(realCall: profile));
      return;
    }
    if (videos == null || !_hasPlayableVideo(videos, profile.id)) {
      emit(
        state._copy(
          busyNotice: ++_busyNoticeId,
          discoverRefreshNotice: _refreshNoticeFor(profile),
        ),
      );
      return;
    }
    _start(profile, videos, emit);
  }

  void _onDurationShown(
    DiscoverVideoCallDurationShown event,
    Emitter<DiscoverVideoCallState> emit,
  ) {
    if (state.videoCall == null) return;
    _shownSeconds = event.seconds;
  }

  /// Sends the call log in the background (errors ignored); once saved,
  /// [DiscoverVideoCallState.callLogNotice] changes so the chat list
  /// reloads.
  void _logCall(String partnerId, int seconds) {
    unawaited(
      Future.sync(
            () => _repository.logCall(
              partnerId,
              status: CallLogStatus.answer,
              // Started by the user from the Call icon.
              callerRole: CallerRole.user,
              durationSeconds: seconds,
            ),
          )
          .then((_) {
            if (!isClosed) add(const _DiscoverVideoCallLogged());
          })
          .catchError((Object _) {}),
    );
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
