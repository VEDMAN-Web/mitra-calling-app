import 'dart:async';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/media/ringtone_service.dart';
import '../../../data/models/partner_videos_response.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/call_limit_repository.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/free_call_repository.dart';

part 'incoming_call_event.dart';
part 'incoming_call_state.dart';

/// How many fake calls were shown since the app process started, in total
/// and for each partner. Lives at app level, so going to Login and back to
/// Home does not reset it; killing the app creates a fresh one (every
/// partner starts again at its 1st call).
class IncomingCallSession {
  /// Calls rung this session, any partner (declined, missed or accepted:
  /// each counts once); picks the wait before the next one (7 s, 15 s,
  /// 20 s, then 45 s).
  int shown = 0;

  /// Calls accepted this session (used when no daily count is available).
  int accepted = 0;

  final Map<String, int> _rung = {};

  /// Calls this partner has rung this session: 0 to
  /// [IncomingCallBloc.callsPerPartner]. Each partner counts on its own.
  int callsOf(String partnerId) => _rung[partnerId] ?? 0;

  /// This partner's next call is ringing now.
  void rang(String partnerId) => _rung[partnerId] = callsOf(partnerId) + 1;
}

/// Runs the fake incoming-call schedule while Home is open (started once the
/// startup popups are closed):
/// - at most [maxCallsPerSession] (3) automatic calls ring per app session,
///   in total, counting every call rung (declined, missed or accepted) from
///   any partner: calls arrive 7 s after the start, then 15 s and 20 s after
///   the previous call ends. After the 3rd call ends, no further automatic
///   call rings until the app is killed and reopened, which starts a fresh
///   session (3 more calls, starting again at 7 s). Each partner's own call
///   also plays its video for 30 s on its 1st call, 60 s on its 2nd and 3rd
///   ([callsPerPartner] guards this per partner, but the 3-per-session cap
///   above is always reached first or at the same time);
/// - no call rings while one is ringing, connecting or on screen, or while
///   a Discover video call is on: the schedule waits and the next interval
///   starts once that call ends;
/// - only 3 video calls can be accepted per day (count saved on the device,
///   reset the next day). Accepting a later call shows the Buy Diamonds
///   popup instead of starting the video call; calls keep coming;
/// - a new install gets one free accepted video call. After it, Accept
///   shows the "Diamonds Ran Out" dialog and the caller waits (no new call
///   rings meanwhile): "Watch Reward Ad" starts the video call, closing the
///   dialog any other way ends the call like a decline.
class IncomingCallBloc extends Bloc<IncomingCallEvent, IncomingCallState> {
  IncomingCallBloc({
    required DiscoverRepository repository,
    required RingtoneService ringtone,
    required IncomingCallSession session,
    CallLimitRepository? callLimit,
    FreeCallRepository? freeCall,
    Random? random,
    bool Function()? isOtherCallActive,
  }) : _repository = repository,
       _isOtherCallActive = isOtherCallActive,
       _ringtone = ringtone,
       _session = session,
       _callLimit = callLimit,
       _freeCall = freeCall,
       _random = random ?? Random(),
       super(const IncomingCallState()) {
    on<IncomingCallStarted>(_onStarted);
    on<_CallDue>(_onCallDue);
    on<IncomingCallDeclined>((_, emit) => _endCall(emit));
    on<IncomingCallAccepted>(_onAccepted);
    on<IncomingCallRewardGranted>(_onRewardGranted);
    on<IncomingCallRewardDismissed>(_onRewardDismissed);
    on<IncomingCallDiamondsSpent>(_onDiamondsSpent);
    on<_VideoCallEnded>((_, emit) => _finishVideoCall(emit));
    on<IncomingCallHungUp>((_, emit) => _finishVideoCall(emit));
    on<IncomingCallDurationShown>(_onDurationShown);
    on<IncomingCallOtherCallChanged>(_onOtherCallChanged);
    on<_RingTimedOut>((_, emit) => _endCall(emit));
    // Everything else stays as it is (copyWith would clear the notices).
    on<_CallLogged>(
      (_, emit) => emit(
        IncomingCallState(
          call: state.call,
          videoCall: state.videoCall,
          videoIndex: state.videoIndex,
          videoDuration: state.videoDuration,
          isPreparing: state.isPreparing,
          limitNotice: state.limitNotice,
          freeCallNotice: state.freeCallNotice,
          pendingCall: state.pendingCall,
          videos: state.videos,
          hostBusyNotice: state.hostBusyNotice,
          isFreeCall: state.isFreeCall,
          hasEnoughDiamonds: state.hasEnoughDiamonds,
          eligibilityNotice: state.eligibilityNotice,
          callLogNotice: ++_callLogNoticeId,
        ),
      ),
    );
  }

  /// Automatic incoming calls each partner may ring per app session.
  static const int callsPerPartner = 3;

  /// Automatic incoming calls rung in total per app session, any partner.
  /// Once reached, the schedule stops until the app is killed and reopened
  /// (a fresh session starts over at [firstCallDelay]).
  static const int maxCallsPerSession = 3;

  /// Several lists in a row held only partners that used up their calls:
  /// the schedule stops (nobody is left to ring).
  static const int _maxExhaustedFetches = 5;

  /// Wait before the session's first call.
  static const Duration firstCallDelay = Duration(seconds: 7);

  /// Wait before the 2nd call, then before the 3rd (after the previous call
  /// ends).
  static const List<Duration> nextCallDelays = [
    Duration(seconds: 15),
    Duration(seconds: 20),
  ];

  static const Duration ringDuration = Duration(seconds: 10);

  /// How long an accepted call lasts before it ends by itself: call 1 30 s,
  /// calls 2 and 3 60 s. The partner's call n plays its `videos[n - 1]`.
  static const List<Duration> videoCallDurations = [
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 60),
  ];

  /// How many different recent profiles to avoid repeating.
  static const int _recentMemory = 5;
  static const int _pageSize = 20;

  final DiscoverRepository _repository;
  final RingtoneService _ringtone;
  final IncomingCallSession _session;

  /// Daily limit for accepted video calls (null = no limit).
  final CallLimitRepository? _callLimit;
  int _limitNoticeId = 0;

  /// The one free video call (null = no free-call rule).
  final FreeCallRepository? _freeCall;
  int _freeCallNoticeId = 0;
  int _callLogNoticeId = 0;
  int _hostBusyNoticeId = 0;
  int _eligibilityNoticeId = 0;

  /// Accept was tapped and the caller's videos are being fetched: a second
  /// Accept (double tap) is ignored meanwhile.
  bool _connecting = false;

  /// Bumped by every Accept and by the ringing call ending, so a videos
  /// response arriving late is dropped.
  int _acceptToken = 0;
  final Random _random;

  /// Whether a call outside this bloc (a Discover video call) is being set
  /// up or is on screen. A call falling due meanwhile does not ring; the
  /// schedule carries on with the next slot.
  final bool Function()? _isOtherCallActive;
  bool get _otherCallActive => _isOtherCallActive?.call() ?? false;

  /// The schedule is on hold until the Discover video call ends.
  bool _waitingForOtherCall = false;

  /// The duration the call screen shows for the current video call.
  int _shownSeconds = 0;

  Timer? _timer;
  bool _started = false;
  int _knownPages = 1;
  final List<String> _recentIds = [];

  /// Lists in a row where every partner had used its calls.
  int _exhaustedFetches = 0;

  void _onStarted(IncomingCallStarted event, Emitter<IncomingCallState> emit) {
    if (_started) return;
    _started = true;
    // Home re-opened later in the same session: carry on where it stopped.
    _scheduleNext();
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () {
      if (!isClosed) add(const _CallDue());
    });
  }

  /// 7 s before the 1st call, 15 s before the 2nd, 20 s before the 3rd,
  /// counting every call rung (declined, missed or accepted). Once
  /// [maxCallsPerSession] calls have rung this session, nothing more is
  /// scheduled: the cap is the single place that stops every caller of this
  /// method (a fresh app session is the only way to ring again). Only one
  /// timer exists at a time.
  void _scheduleNext() {
    final shown = _session.shown;
    if (shown >= maxCallsPerSession) {
      _timer?.cancel();
      return;
    }
    _schedule(shown == 0 ? firstCallDelay : nextCallDelays[shown - 1]);
  }

  /// A Discover video call started or ended. While it is on, no incoming
  /// call is scheduled; when it ends the pending interval starts again.
  void _onOtherCallChanged(
    IncomingCallOtherCallChanged event,
    Emitter<IncomingCallState> emit,
  ) {
    if (!_started) return;
    // This bloc's own call (ringing, connecting, on screen, dialog) keeps
    // its own timers; the schedule resumes when it ends.
    final ownCallActive =
        state.call != null ||
        state.videoCall != null ||
        state.pendingCall != null;
    if (event.active) {
      if (ownCallActive) return;
      _timer?.cancel();
      _waitingForOtherCall = true;
      return;
    }
    if (!_waitingForOtherCall) return;
    _waitingForOtherCall = false;
    if (!ownCallActive && !state.isPreparing) _scheduleNext();
  }

  /// Which of the partner's calls is on: picks `videos[0]`, `[1]` or `[2]`
  /// and the length (30 s, 60 s, 60 s). The server's own `video.index` is
  /// used when it sends one (the authority: it knows which videos this
  /// user already watched); counting this partner's calls ourselves is
  /// only a fallback for an older response with no `index`.
  int _resolveIndex(PartnerVideosResponse r, String partnerId) {
    final serverIndex = r.index;
    if (serverIndex != null) {
      return serverIndex.clamp(0, videoCallDurations.length - 1);
    }
    return (_session.callsOf(partnerId) - 1).clamp(
      0,
      videoCallDurations.length - 1,
    );
  }

  Future<void> _onCallDue(
    _CallDue event,
    Emitter<IncomingCallState> emit,
  ) async {
    // Never two calls at once, and never during a video call or while the
    // "Diamonds Ran Out" dialog holds a caller.
    if (state.call != null ||
        state.videoCall != null ||
        state.pendingCall != null ||
        state.isPreparing) {
      return;
    }
    // Another call is on: wait for it to end (then the interval restarts).
    if (_otherCallActive) {
      _waitingForOtherCall = true;
      return;
    }
    emit(state.copyWith(isPreparing: true));
    final profile = await _pickProfile();
    if (isClosed) return;
    // A call started elsewhere while the caller was picked: do not ring.
    if (profile != null && _otherCallActive) {
      emit(state.copyWith(isPreparing: false));
      _waitingForOtherCall = true;
      return;
    }
    if (profile == null) {
      emit(state.copyWith(isPreparing: false));
      // Everybody on the list used their calls (again and again): stop.
      if (_exhaustedFetches >= _maxExhaustedFetches) return;
      // No profile available (error / empty): try again on the next slot.
      _scheduleNext();
      return;
    }
    _session.shown++;
    _session.rang(profile.id);
    _remember(profile.id);
    emit(state.copyWith(isPreparing: false, call: profile));
    unawaited(_ringtone.start());
    _timer?.cancel();
    _timer = Timer(ringDuration, () {
      if (!isClosed) add(const _RingTimedOut());
    });
  }

  /// A random Exclusive profile (`isVip=false`, never VIP) from the
  /// Discover API that was not shown recently.
  Future<ProfileModel?> _pickProfile() async {
    try {
      // Look at a random page once the API has shown there are several.
      final page = 1 + _random.nextInt(_knownPages);
      var response = await _repository.getProfiles(
        page: page,
        limit: _pageSize,
        isVip: false,
      );
      if (response.profiles.isEmpty && page > 1) {
        _knownPages = 1;
        response = await _repository.getProfiles(
          page: 1,
          limit: _pageSize,
          isVip: false,
        );
      }
      if (response.hasMore && response.page >= _knownPages) {
        _knownPages = response.page + 1;
      }
      final listed = [
        for (final p in response.profiles)
          // Exclusive only: a VIP profile is skipped even if one comes back.
          if (p.name.trim().isNotEmpty && !p.isVip) p,
      ];
      // A partner that already rang its 3 calls never rings again.
      final all = [
        for (final p in listed)
          if (_session.callsOf(p.id) < callsPerPartner) p,
      ];
      if (all.isEmpty) {
        if (listed.isNotEmpty) _exhaustedFetches++;
        return null;
      }
      _exhaustedFetches = 0;
      var pool = [
        for (final p in all)
          if (!_recentIds.contains(p.id)) p,
      ];
      if (pool.isEmpty) {
        // Everything was shown lately: just avoid the very last one.
        pool = [
          for (final p in all)
            if (_recentIds.isEmpty || p.id != _recentIds.last) p,
        ];
        if (pool.isEmpty) pool = all;
      }
      return pool[_random.nextInt(pool.length)];
    } catch (_) {
      return null;
    }
  }

  void _remember(String id) {
    _recentIds
      ..remove(id)
      ..add(id);
    if (_recentIds.length > _recentMemory) _recentIds.removeAt(0);
  }

  /// Ringing -> video call. The schedule stays paused (no timer runs) until
  /// the call ends; the call already counted as one of the session's calls.
  ///
  /// Daily limit: once today's accepted calls are used up, Accept does not
  /// start a video call. The ringing call ends like a decline (the schedule
  /// carries on) and the UI shows the limit dialog.
  Future<void> _onAccepted(
    IncomingCallAccepted event,
    Emitter<IncomingCallState> emit,
  ) async {
    final profile = state.call;
    if (profile == null || _connecting) return;
    _connecting = true;
    final token = ++_acceptToken;
    _timer?.cancel();
    unawaited(_ringtone.stop());
    // Held until the whole pipeline below (including the eligibility
    // check inside _startVideoCall) is done, so a double tap arriving
    // during any of its awaits is still ignored.
    try {
      // First the caller's videos (`GET /api/discover/{partnerId}/videos`),
      // once per Accept; the call screen plays this very response.
      PartnerVideosResponse? videos;
      try {
        videos = await _repository.getPartnerVideos(profile.id);
      } catch (e) {
        debugPrint('[CALL CHECK] incoming partner=${profile.id} failed: $e');
        videos = null;
      }
      // Declined (or closed) while the videos loaded: nothing more to do.
      if (emit.isDone || token != _acceptToken) return;
      if (state.call?.id != profile.id) return;
      if (videos == null || !_hasPlayableVideo(videos, profile.id)) {
        // No video to play: no call screen. Logged like a declined call,
        // "The Host is Busy" shows, and the schedule carries on.
        _logCall(profile.id, CallLogStatus.reject, 0);
        emit(IncomingCallState(hostBusyNotice: ++_hostBusyNoticeId));
        _scheduleNext();
        return;
      }
      // Everything below runs without pausing, so a second Accept (double
      // tap) arriving meanwhile always finds no ringing call and is
      // ignored (until this whole try block returns).
      final freeCall = _freeCall;
      if (freeCall != null && freeCall.isFreeCallUsed) {
        // Ask `check-eligibility` so the dialog offers "Spend Diamonds"
        // when there are enough, "Buy Diamonds" otherwise.
        bool hasEnough;
        try {
          final result = await _repository.checkCallEligibility(profile.id);
          hasEnough = result.hasEnoughDiamonds;
        } catch (e) {
          debugPrint(
            '[CALL CHECK] eligibility partner=${profile.id} failed: $e',
          );
          hasEnough = false;
        }
        if (emit.isDone || token != _acceptToken) return;
        if (state.call?.id != profile.id) return;
        // The caller waits for the dialog's answer (spend, buy, or ad).
        emit(
          IncomingCallState(
            pendingCall: profile,
            videos: videos,
            hasEnoughDiamonds: hasEnough,
            freeCallNotice: ++_freeCallNoticeId,
          ),
        );
        return;
      }
      await _startVideoCall(profile, emit, videos: videos, token: token);
    } finally {
      _connecting = false;
    }
  }

  /// The video this call would play (the partner's call n plays
  /// `videos[n - 1]`), as a URL a player can stream, sent for this very
  /// partner.
  bool _hasPlayableVideo(PartnerVideosResponse r, String partnerId) {
    final otherPartner = r.id.isNotEmpty && r.id != partnerId;
    final index = _resolveIndex(r, partnerId);
    final url = otherPartner ? null : r.callVideoUrl(index);
    if (kDebugMode) {
      debugPrint(
        '[CALL CHECK] incoming partner=$partnerId index=$index response: '
        '_id=${r.id} video=${r.video} videos=${r.videos} -> playable URL: '
        '${url ?? '(none)'}${otherPartner ? ' (another partner)' : ''}',
      );
    }
    return url != null;
  }

  /// "Watch Ad" (no real ad yet, treated as watched): the waiting caller's
  /// video call starts at once, even when today's limit is used up.
  void _onRewardGranted(
    IncomingCallRewardGranted event,
    Emitter<IncomingCallState> emit,
  ) {
    final profile = state.pendingCall;
    if (profile == null) return;
    unawaited(
      _startVideoCall(profile, emit, rewarded: true, videos: state.videos),
    );
  }

  /// "Spend Diamonds & Continue" on the `check-eligibility` dialog (enough
  /// diamonds): the waiting caller's video call starts at once.
  void _onDiamondsSpent(
    IncomingCallDiamondsSpent event,
    Emitter<IncomingCallState> emit,
  ) {
    final profile = state.pendingCall;
    if (profile == null) return;
    unawaited(
      _startVideoCall(
        profile,
        emit,
        diamondsConfirmedSpent: true,
        videos: state.videos,
      ),
    );
  }

  /// The dialog was closed without the reward ad: the waiting call ends
  /// like a declined one and the schedule carries on.
  void _onRewardDismissed(
    IncomingCallRewardDismissed event,
    Emitter<IncomingCallState> emit,
  ) {
    final profile = state.pendingCall;
    if (profile == null) return;
    _logCall(profile.id, CallLogStatus.reject, 0);
    emit(const IncomingCallState());
    _scheduleNext();
  }

  /// Starts the video call with [profile], unless today's limit is used up
  /// ([rewarded]: the user watched the ad, so the call always connects), or
  /// the `check-eligibility` API has not yet been asked for this normal
  /// (not free, not rewarded) call ([diamondsConfirmedSpent]: "Spend
  /// Diamonds & Continue" was already tapped on that answer, so the call
  /// connects without asking again).
  ///
  /// [token] (the Accept that is driving this call) is checked again after
  /// the eligibility request: a decline or a new Accept arriving during it
  /// drops this one.
  Future<void> _startVideoCall(
    ProfileModel profile,
    Emitter<IncomingCallState> emit, {
    bool rewarded = false,
    bool diamondsConfirmedSpent = false,
    PartnerVideosResponse? videos,
    int? token,
  }) async {
    final freeCall = _freeCall;
    final limit = _callLimit;
    // The app's one free first call: no payment dialog (not even the daily
    // limit's Diamond Purchase).
    final isFreeCall = freeCall != null && !freeCall.isFreeCallUsed;
    if (!rewarded && !isFreeCall && limit != null && !limit.canAcceptToday) {
      emit(IncomingCallState(limitNotice: ++_limitNoticeId));
      // No video call took place: logged like a declined call.
      _logCall(profile.id, CallLogStatus.reject, 0);
      _scheduleNext();
      return;
    }
    // Whether there are enough diamonds for this call, asked once per
    // Accept; skipped for a free or rewarded call, or once "Spend Diamonds
    // & Continue" already answered it.
    if (!rewarded && !isFreeCall && !diamondsConfirmedSpent) {
      bool hasEnough;
      try {
        final result = await _repository.checkCallEligibility(profile.id);
        hasEnough = result.hasEnoughDiamonds;
      } catch (e) {
        debugPrint('[CALL CHECK] eligibility partner=${profile.id} failed: $e');
        hasEnough = false;
      }
      if (emit.isDone) return;
      if (token != null && token != _acceptToken) return;
      // The caller waits for the dialog's answer (spend, buy, or ad).
      emit(
        IncomingCallState(
          pendingCall: profile,
          videos: videos,
          hasEnoughDiamonds: hasEnough,
          eligibilityNotice: ++_eligibilityNoticeId,
        ),
      );
      return;
    }
    // The partner's 1st, 2nd or 3rd call: videos[0], [1] or [2] (the
    // server's own `video.index` when it sent one).
    final index = videos != null
        ? _resolveIndex(videos, profile.id)
        : (_session.callsOf(profile.id) - 1).clamp(
            0,
            videoCallDurations.length - 1,
          );
    _session.accepted++;
    _shownSeconds = 0;
    final duration = videoCallDurations[index];
    emit(
      IncomingCallState(
        videoCall: profile,
        videoIndex: index,
        videoDuration: duration,
        videos: videos,
        isFreeCall: isFreeCall,
      ),
    );
    // Counted exactly once per accepted call (saved in the background).
    if (limit != null) unawaited(limit.recordAccepted());
    // Only an accepted call uses the free call (saved in the background).
    if (freeCall != null) unawaited(freeCall.markFreeCallUsed());
    _timer = Timer(duration, () {
      if (!isClosed) add(const _VideoCallEnded());
    });
  }

  /// The video call is over (30 seconds passed, or the user pressed End):
  /// back to normal, and the schedule resumes with the next pending call
  /// (if any are left this session). This partner's 3rd (last) call ending
  /// shows "The Host is Busy" instead, same as Accept finding no video: this
  /// bloc only ever rings Exclusive partners, so the UI hides it from
  /// Discover with a fresh list.
  void _finishVideoCall(Emitter<IncomingCallState> emit) {
    final profile = state.videoCall;
    if (profile == null) return;
    _timer?.cancel();
    // The duration the call screen showed when the call ended.
    _logCall(profile.id, CallLogStatus.answer, _shownSeconds);
    _shownSeconds = 0;
    final wasLastCall = state.videoIndex >= videoCallDurations.length - 1;
    emit(
      wasLastCall
          ? IncomingCallState(hostBusyNotice: ++_hostBusyNoticeId)
          : const IncomingCallState(),
    );
    _scheduleNext();
  }

  void _endCall(Emitter<IncomingCallState> emit) {
    final profile = state.call;
    if (profile == null) return;
    _timer?.cancel();
    // An Accept still loading the videos is cancelled.
    _connecting = false;
    _acceptToken++;
    // Declined, or missed (rang 10 s without an answer).
    _logCall(profile.id, CallLogStatus.reject, 0);
    unawaited(_ringtone.stop());
    emit(const IncomingCallState());
    _scheduleNext();
  }

  /// Keeps the duration the call screen shows, for the call log.
  void _onDurationShown(
    IncomingCallDurationShown event,
    Emitter<IncomingCallState> emit,
  ) {
    if (state.videoCall == null) return;
    _shownSeconds = event.seconds;
  }

  /// Sends the call log in the background: the call flow never waits for
  /// it, and a failure is ignored. Called once per call outcome (the state
  /// checks above let each outcome through only once). Once saved, the
  /// state's [IncomingCallState.callLogNotice] changes so the chat list
  /// reloads (only then does the server's list include this call).
  void _logCall(String partnerId, CallLogStatus status, int seconds) {
    unawaited(
      Future.sync(
            () => _repository.logCall(
              partnerId,
              status: status,
              // Incoming call: the partner called the user.
              callerRole: CallerRole.partner,
              durationSeconds: seconds,
            ),
          )
          .then((_) {
            if (!isClosed) add(const _CallLogged());
          })
          .catchError((Object _) {}),
    );
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    unawaited(_ringtone.stop());
    return super.close();
  }
}
