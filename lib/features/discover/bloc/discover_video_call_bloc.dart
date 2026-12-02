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
    on<DiscoverRealCallFinished>(
      (_, emit) => emit(state._copy(clearRealCall: true)),
    );
    on<_DiscoverVideoCallLogged>(
      (_, emit) => emit(state._copy(callLogNotice: ++_callLogNoticeId)),
    );
  }

  /// How long a call lasts before it ends by itself.
  final Duration callDuration;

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
      // "The Host is Busy", then a fresh Discover list.
      emit(
        state._copy(
          clearChecking: true,
          busyNotice: ++_busyNoticeId,
          discoverRefreshNotice: ++_discoverRefreshNoticeId,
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

  void _start(
    ProfileModel profile,
    PartnerVideosResponse videos,
    Emitter<DiscoverVideoCallState> emit, {
    bool isFreeCall = false,
  }) {
    _timer?.cancel();
    _shownSeconds = 0;
    emit(
      state._copy(
        videoCall: profile,
        videos: videos,
        isFreeCall: isFreeCall,
        clearPending: true,
        clearChecking: true,
      ),
    );
    _timer = Timer(callDuration, () {
      if (!isClosed) add(const _DiscoverVideoCallTimedOut());
    });
  }

  /// The call is over (time is up, or End): logged with the duration the
  /// screen showed, and the screen closes.
  void _finish(Emitter<DiscoverVideoCallState> emit) {
    final profile = state.videoCall;
    if (profile == null) return;
    _timer?.cancel();
    _logCall(profile.id, _shownSeconds);
    _shownSeconds = 0;
    emit(
      state._copy(clearVideoCall: true, clearVideos: true, isFreeCall: false),
    );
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
