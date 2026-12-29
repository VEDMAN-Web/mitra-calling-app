import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/call/real_call_engine.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/chat_log.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../core/permissions/permission_service.dart';
import '../../../data/models/call_emoji.dart';
import '../../../data/models/diamond_balance_response.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/free_call_repository.dart';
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
/// [realCallDuration] (59 s) / [freeCallDuration] (20 s) passing: both send
/// `call:end {callId}`).
/// `call:declined` and `call:missed` close the ringing screen.
///
/// The call log is written by the server for these calls, so nothing is
/// posted to the call-log API.
class RealCallBloc extends Bloc<RealCallEvent, RealCallState> {
  RealCallBloc({
    required RealCallRepository repository,
    required RealCallEngine engine,
    required PermissionService permissions,
    FreeCallRepository? freeCall,
    this.realCallDuration = const Duration(seconds: 59),
    this.freeCallDuration = const Duration(
      seconds: FreeCallRepository.callSeconds,
    ),
    this.noAnswerTimeout = const Duration(seconds: 15),
    this.continuePromptTimeout = const Duration(seconds: 15),
    bool Function()? isOtherCallActive,
    int? Function()? currentDiamondBalance,
    void Function(int balance)? onDiamondBalanceUpdated,
    void Function()? onBalanceRefreshRequested,
  }) : _isOtherCallActive = isOtherCallActive,
       _currentDiamondBalance = currentDiamondBalance,
       _onDiamondBalanceUpdated = onDiamondBalanceUpdated,
       _onBalanceRefreshRequested = onBalanceRefreshRequested,
       _freeCall = freeCall,
       _repository = repository,
       _engine = engine,
       _permissions = permissions,
       super(const RealCallState()) {
    on<RealCallRequested>(_onRequested);
    on<RealCallEndPressed>(_onEndPressed);
    on<RealCallCancelSilently>(_onCancelSilently);
    on<RealCallAcceptPressed>(_onAcceptPressed);
    on<RealCallDeclinePressed>(_onDeclinePressed);
    on<RealCallMuteToggled>(_onMuteToggled);
    on<RealCallCameraToggled>(_onCameraToggled);
    on<RealCallCameraFlipped>((_, _) => _engine.switchCamera());
    on<_RealCallSocketEvent>(_onSocketEvent);
    on<_RealCallEngineEvent>(_onEngineEvent);
    on<_RealCallIncoming>(_onIncoming);
    on<_RealCallTick>(
      (_, emit) => emit(state.copyWith(seconds: state.seconds + 1)),
    );
    on<_RealCallNoAnswerTimedOut>(_onNoAnswerTimedOut);
    on<_RealCallDurationReached>(_onDurationReached);
    on<RealCallContinueCheckStarted>(_onContinueCheckStarted);
    on<RealCallContinueConfirmed>(_onContinueConfirmed);
    on<RealCallContinueDeclined>(_onContinueDeclined);
    on<_RealCallContinueTimedOut>(_onContinueTimedOut);
    on<RealCallDiamondBalanceSynced>(_onDiamondBalanceSynced);
    on<RealCallLowDiamondDismissed>(_onLowDiamondDismissed);
    on<RealCallEmojiSent>(_onEmojiSent);
    _subscriptions = [
      _repository.events.listen((e) => add(_RealCallSocketEvent(e))),
      _engine.events.listen((e) => add(_RealCallEngineEvent(e))),
      _repository.incomingCalls.listen((c) => add(_RealCallIncoming(c))),
    ];
  }

  /// Whether a video call outside this bloc is on (or being set up): an
  /// incoming call meanwhile is declined.
  final bool Function()? _isOtherCallActive;

  /// Latest loaded user diamond balance from the app's shared DiamondBloc.
  final int? Function()? _currentDiamondBalance;

  /// Pushes every server-reported diamond balance immediately into the app's
  /// shared balance store (even during `call:ended` or `call:end` ack).
  final void Function(int balance)? _onDiamondBalanceUpdated;

  /// Requests a silent `GET /api/diamonds/balance` refresh after `call:end`
  /// completes on the server so final billing is reflected everywhere.
  final void Function()? _onBalanceRefreshRequested;

  final RealCallRepository _repository;
  final RealCallEngine _engine;
  final PermissionService _permissions;
  final FreeCallRepository? _freeCall;
  late final List<StreamSubscription<Object?>> _subscriptions;

  String? _callId;
  String _channel = '';
  String _token = '';
  int? _uid;
  int? _intervalSeconds;
  bool _isFreeCall = false;
  int _freeCallSeconds = 0;
  int _incomingFreeCallSeconds = 0;
  bool _wasIncoming = false;

  /// How long a normal real call is kept up before it ends itself (59 s unless
  /// a test overrides it).
  final Duration realCallDuration;

  /// How long a new user's first free call is kept up (30 s unless overridden).
  final Duration freeCallDuration;

  /// How long the connecting wait after [noAnswerTimeout] with no answer yet.
  final Duration noAnswerTimeout;

  /// How long to wait for the user's Continue Call dialog choice before
  /// automatically ending the call.
  final Duration continuePromptTimeout;

  /// End was pressed before `call:start` was answered.
  bool _cancelRequested = false;

  /// [RealCallCancelSilently] arrived before `call:start` was answered: the
  /// call ends quietly (no message) once the ack arrives.
  bool _cancelSilently = false;
  Timer? _ticker;

  /// [noAnswerTimeout] passed, `call:missed` arrived, or the partner cut the
  /// ringing call: a later `call:accepted` (or declined / missed / ended) is
  /// ignored.
  bool _unanswered = false;

  /// The partner cut the ringing call or server already closed it (`call:missed`
  /// / Case 5 busy wait with no `callId`): there is no call left to `call:end`.
  bool _partnerCut = false;

  /// Whether this call reached [RealCallStatus.active].
  bool _wasActive = false;

  /// Whether this bloc called [_engine.join] for the current call.
  bool _joinedEngine = false;

  /// Case 5: `call:start` returned `"Partner is busy"`, waiting 10 s before
  /// calling `POST /api/calls/agora-token`.
  bool _busyWaiting = false;

  /// Auto-ends free calls after [freeCallDuration] or triggers Continue Call
  /// dialog after [realCallDuration].
  Timer? _autoEndTimer;

  /// Fallback timeout while waiting for a Continue Call dialog response.
  Timer? _continueDecisionTimer;

  /// Guards against duplicate concurrent `_endCall` / `call:end` dispatches.
  bool _ending = false;

  /// Explicit `showTimer` flag sent by the backend (`false` when balance > 100).
  bool? _serverShowTimer;

  /// Per-call guard so the low-diamond popup only triggers once per transition.
  bool _hasShownLowDiamondPopup = false;

  /// Threshold used for the low-diamond transition (defaults to 20 diamonds).
  int _lowDiamondThreshold = 20;

  /// Client-side 300ms throttle timestamp for live call emoji taps.
  DateTime? _lastEmojiSentAt;

  /// True while native camera/mic permission dialogs are on screen.
  bool _requestingPermissions = false;

  /// Whether native media permission dialogs are currently active.
  bool get isRequestingPermissions => _requestingPermissions;

  /// Ends the connecting wait after [noAnswerTimeout] with no answer yet.
  Timer? _noAnswerTimer;

  bool _computeShowTimer({
    int? balance,
    int? publisherUid,
    bool? isFreeCall,
  }) {
    if ((isFreeCall ?? _isFreeCall) ||
        (publisherUid ?? state.publisherUid) != null) {
      return true;
    }
    if (_serverShowTimer != null) return _serverShowTimer!;
    final effectiveBalance =
        balance ?? state.diamondBalance ?? _currentDiamondBalance?.call();
    if (effectiveBalance != null) {
      return effectiveBalance <= 100;
    }
    return true;
  }

  Future<void> _onRequested(
    RealCallRequested event,
    Emitter<RealCallState> emit,
  ) async {
    if (state.isCallActive) return;
    final profile = event.profile;
    _cancelRequested = false;
    _cancelSilently = false;
    _unanswered = false;
    _partnerCut = false;
    _wasActive = false;
    _joinedEngine = false;
    _busyWaiting = false;
    _ending = false;
    _serverShowTimer = null;
    _hasShownLowDiamondPopup = false;
    _lowDiamondThreshold = 20;
    _continueDecisionTimer?.cancel();
    _continueDecisionTimer = null;
    _freeCall?.callStarting();
    _isFreeCall = event.isFreeCall;
    _freeCallSeconds = event.isFreeCall ? freeCallDuration.inSeconds : 0;
    _incomingFreeCallSeconds = 0;
    _wasIncoming = false;
    _callId = null;
    _uid = null;
    _intervalSeconds = null;
    ChatLog.log('CALL_REAL', 'start: partnerId=${profile.id}');
    ChatLog.log(
      ChatLog.agora,
      'call initiation -> partnerId=${profile.id} partnerName=${profile.name}',
    );
    emit(
      RealCallState(
        status: RealCallStatus.starting,
        profile: profile,
        isFreeCall: _isFreeCall,
        freeCallSeconds: _freeCallSeconds,
        showTimer: _computeShowTimer(isFreeCall: _isFreeCall),
        endNotice: state.endNotice,
        offlineDialogNotice: state.offlineDialogNotice,
        busyDialogNotice: state.busyDialogNotice,
        freeTrialStartedNotice: state.freeTrialStartedNotice,
        continueCallNotice: state.continueCallNotice,
        lowDiamondNotice: state.lowDiamondNotice,
        lowDiamondBalance: state.lowDiamondBalance,
        lowDiamondRequired: state.lowDiamondRequired,
        lowDiamondMessage: state.lowDiamondMessage,
        emojiNotice: state.emojiNotice,
        lastEmoji: state.lastEmoji,
        lastEmojiFromPartner: state.lastEmojiFromPartner,
        incomingCallFinishedNotice: state.incomingCallFinishedNotice,
        lastIncomingProfile: state.lastIncomingProfile,
      ),
    );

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
    CallStartAck? ack;
    try {
      ack = await _repository.startCall(profile.id);
      _callId = ack.callId;
      _channel = ack.channel;
      _token = ack.token;
      _uid = ack.uid;
      _intervalSeconds = ack.intervalSeconds;
      if (ack.showTimer != null) _serverShowTimer = ack.showTimer;
      if (ack.freeCallSeconds > 0 && !_isFreeCall) {
        _isFreeCall = true;
        _freeCallSeconds = ack.freeCallSeconds;
      }
      if (ack.diamondBalance != null) {
        _onDiamondBalanceUpdated?.call(ack.diamondBalance!);
      }
      if (ack.showTimer != null ||
          ack.diamondBalance != null ||
          _isFreeCall) {
        emit(
          state.copyWith(
            isFreeCall: _isFreeCall,
            freeCallSeconds: _freeCallSeconds,
            diamondBalance: ack.diamondBalance ?? state.diamondBalance,
            showTimer: _computeShowTimer(
              balance: ack.diamondBalance,
              publisherUid: ack.publisherUid,
              isFreeCall: _isFreeCall,
            ),
          ),
        );
      }
      ChatLog.log(
        'CALL_REAL',
        'call:start ok callId=${ack.callId} channel=${ack.channel}',
      );
      ChatLog.log(
        ChatLog.agora,
        'call:start ack -> callId=${ack.callId} channel=${ack.channel} '
        'tokenReceived=${ack.token.isNotEmpty} tokenLength=${ack.token.length}'
        '${ack.uid != null ? ' uid=${ack.uid}' : ''}'
        '${ack.publisherUid != null ? ' publisherUid=${ack.publisherUid}' : ''}',
      );
    } catch (e, stack) {
      ChatLog.failure('call:start failed', e, stack);
      ChatLog.log(ChatLog.agora, 'call:start FAILED: $e');
      if (e is ApiException) {
        final normalized = e.message.trim().toLowerCase();
        // Case 1: Partner Offline -> close calling screen & show Offline dialog.
        if (normalized == 'partner is offline') {
          _finish(emit, '', silent: true, offlineDialog: true);
          return;
        }
        // Case 5: Partner Already Busy -> show ringing/wait for 10s, then
        // call POST /api/calls/agora-token { partnerId }.
        if (normalized == 'partner is busy') {
          if (emit.isDone) return;
          if (_cancelRequested) {
            final silent = _cancelSilently;
            _cancelSilently = false;
            _finish(emit, AppStrings.realCallCancelled, silent: silent);
            return;
          }
          _busyWaiting = true;
          _partnerCut = true;
          emit(state.copyWith(status: RealCallStatus.ringing));
          _noAnswerTimer?.cancel();
          _noAnswerTimer = Timer(noAnswerTimeout, () {
            if (!isClosed) add(const _RealCallNoAnswerTimedOut());
          });
          return;
        }
        if (normalized.contains('no unwatched videos')) {
          _finish(
            emit,
            '',
            silent: true,
            busyDialog: true,
            endReason: 'no_videos',
          );
          return;
        }
      }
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

    // If the ack marks a fake partner while also carrying a legacy
    // publisherUid, fall through to POST /api/calls/agora-token (Direct Video)
    // because Agora Cloud Player has been removed on the backend.
    if (ack.publisherUid != null) {
      if (ack.isReal == false) {
        ChatLog.log(
          ChatLog.agora,
          'call:start ack has isReal=false → routing to direct-video fallback',
        );
        _unanswered = true;
        _partnerCut = true;
        emit(state.copyWith(noAnswerNotice: state.noAnswerNotice + 1));
        return;
      }
      ChatLog.log(
        ChatLog.agora,
        'call:start ack has publisherUid=${ack.publisherUid} '
        '(fake partner) → joining Agora immediately',
      );
      emit(state.copyWith(publisherUid: ack.publisherUid));
      await _joinAgoraChannel(_callId!, _channel, emit);
      return;
    }

    // Wait for `call:accepted`, `call:declined`, or `call:missed` (at 10 s).
    // For fake partners (`ack.isReal == false`), trigger fallback at 10 s
    // directly; for real partners keep a slightly longer safety timer.
    emit(state.copyWith(status: RealCallStatus.ringing));
    final safetyTimeout =
        ack.isReal == false || noAnswerTimeout < const Duration(seconds: 2)
        ? noAnswerTimeout
        : noAnswerTimeout + const Duration(seconds: 5);
    _noAnswerTimer?.cancel();
    _noAnswerTimer = Timer(safetyTimeout, () {
      if (!isClosed) add(const _RealCallNoAnswerTimedOut());
    });
  }

  Future<bool> _ensureMediaPermissions() async {
    _requestingPermissions = true;
    try {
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
    } finally {
      _requestingPermissions = false;
    }
  }

  Future<void> _onSocketEvent(
    _RealCallSocketEvent e,
    Emitter<RealCallState> emit,
  ) async {
    final id = _callId;
    final eventId = e.event.callId.trim();
    // Events of another call (or after this one ended) are not ours.
    // For `call:ended`, accept an empty `callId` when a call is active so a
    // server terminate signal without `callId` still ends the call cleanly.
    if (!state.isCallActive) {
      if (e.event.name == 'call:ended') {
        ChatLog.log(ChatLog.agora, 'call:ended ignored: no active call');
      }
      return;
    }
    if (e.event.name == 'call:ended') {
      if (id != null && eventId.isNotEmpty && eventId != id.trim()) {
        ChatLog.log(
          ChatLog.agora,
          'call:ended ignored: eventCallId=$eventId != activeCallId=$id',
        );
        return;
      }
    } else if (id == null || eventId != id.trim()) {
      return;
    }
    if (_unanswered &&
        !(e.event.name == 'call:ended' &&
            (state.status == RealCallStatus.active ||
                state.status == RealCallStatus.connecting))) {
      if (e.event.name == 'call:ended') {
        ChatLog.log(
          ChatLog.agora,
          'call:ended ignored: call already unanswered in status=${state.status.name}',
        );
      }
      return;
    }
    switch (e.event.name) {
      case 'call:accepted':
        if (state.status != RealCallStatus.ringing || id == null) return;
        _noAnswerTimer?.cancel();
        final channel = '${e.event.data['channel'] ?? ''}';
        final rawShowTimer = e.event.data['showTimer'];
        if (rawShowTimer is bool) _serverShowTimer = rawShowTimer;
        final acceptedBalance = readDiamondBalance(e.event.data);
        if (acceptedBalance != null) {
          _onDiamondBalanceUpdated?.call(acceptedBalance);
        }
        emit(
          state.copyWith(
            diamondBalance: acceptedBalance ?? state.diamondBalance,
            showTimer: _computeShowTimer(balance: acceptedBalance),
          ),
        );
        ChatLog.log(ChatLog.agora, 'call:accepted callId=$id');
        await _joinAgoraChannel(id, channel, emit);
      case 'call:declined':
        ChatLog.log(ChatLog.agora, 'call:declined callId=$id');
        // Case 2: Partner online & cuts call within 10s -> close calling
        // screen and show "Partner is Busy" dialog (no video flow, no
        // diamonds deducted).
        _noAnswerTimer?.cancel();
        _partnerCut = true;
        if (state.status == RealCallStatus.ringing ||
            state.status == RealCallStatus.starting) {
          _finish(emit, '', silent: true, busyDialog: true);
        } else {
          _finish(emit, AppStrings.realCallDeclined);
        }
      case 'call:missed':
        ChatLog.log(ChatLog.agora, 'call:missed callId=$id');
        // While incoming (we never answered in time either): dismiss
        // quietly, same as a call that never reached "ongoing".
        if (state.status == RealCallStatus.incoming) {
          _finish(emit, '', silent: true);
        } else {
          // Case 4: No answer for 10s (both isReal: true unanswered and
          // isReal: false) -> immediately call POST /api/calls/agora-token.
          _noAnswerTimer?.cancel();
          _unanswered = true;
          _partnerCut = true;
          emit(state.copyWith(noAnswerNotice: state.noAnswerNotice + 1));
        }
      case 'call:ended':
        final seconds = e.event.data['durationSeconds'];
        final reason = '${e.event.data['reason'] ?? ''}';
        final endedBalance = readDiamondBalance(e.event.data);
        if (endedBalance != null) {
          _onDiamondBalanceUpdated?.call(endedBalance);
        }
        ChatLog.log(
          ChatLog.agora,
          'call:ended callId=$id reason=$reason durationSeconds=$seconds'
          '${endedBalance != null ? ' diamondBalance=$endedBalance' : ''}',
        );
        // The caller hung up (or the ring timed out server-side) before we
        // responded: we never joined anything, so just dismiss.
        if (state.status == RealCallStatus.incoming) {
          _finish(emit, '', silent: true);
        } else if (state.status == RealCallStatus.ringing &&
            reason != 'out_of_diamonds') {
          _onPartnerCut(emit);
        } else {
          final wasFree = _isFreeCall;
          if (reason == 'out_of_diamonds' && wasFree) {
            unawaited(_freeCall?.markFreeCallUsed(userId: _repository.userId));
          }
          final message = (reason == 'out_of_diamonds' && wasFree)
              ? AppStrings.freeTrialEndedPrompt(
                  _freeCallSeconds > 0 ? _freeCallSeconds : 30,
                )
              : _endedMessage(
                  reason,
                  seconds is num ? seconds.toInt() : state.seconds,
                );
          _finish(
            emit,
            message,
            endReason: reason.isEmpty ? null : reason,
            endedWasFreeTrial: wasFree,
          );
        }
      case 'call:free_trial_started':
        final rawSec = e.event.data['freeCallSeconds'];
        final freeSeconds = rawSec is num
            ? rawSec.toInt()
            : (int.tryParse('$rawSec') ?? 30);
        final resolvedSeconds = freeSeconds > 0 ? freeSeconds : 30;
        final wasAlreadyFree = _isFreeCall;
        _isFreeCall = true;
        _freeCallSeconds = resolvedSeconds;
        unawaited(_freeCall?.markFreeCallUsed(userId: _repository.userId));
        emit(
          state.copyWith(
            isFreeCall: true,
            freeCallSeconds: resolvedSeconds,
            freeTrialStartedNotice: state.freeTrialStartedNotice + 1,
          ),
        );
        if (state.status == RealCallStatus.active && !wasAlreadyFree) {
          _startActiveDurationTimer();
        }
      case 'call:diamonds_deducted':
        if (_isFreeCall) break;
        final rawShowTimer = e.event.data['showTimer'];
        if (rawShowTimer is bool) _serverShowTimer = rawShowTimer;
        final parsedBalance = readDiamondBalance(e.event.data);
        if (parsedBalance != null) {
          _onDiamondBalanceUpdated?.call(parsedBalance);
        }
        final nextShowTimer = _computeShowTimer(balance: parsedBalance);
        final rawThreshold = e.event.data['lowDiamondThreshold'];
        if (rawThreshold is num && rawThreshold.toInt() > 0) {
          _lowDiamondThreshold = rawThreshold.toInt();
        }
        final isLowDiamonds = e.event.data['isLowDiamonds'] == true;
        final shouldTriggerLowPopup =
            isLowDiamonds &&
            !_hasShownLowDiamondPopup &&
            state.status == RealCallStatus.active &&
            state.publisherUid == null;
        if (shouldTriggerLowPopup) {
          _hasShownLowDiamondPopup = true;
        }
        if (parsedBalance != null ||
            rawShowTimer is bool ||
            shouldTriggerLowPopup) {
          ChatLog.log(
            ChatLog.agora,
            'call:diamonds_deducted callId=$id '
            'diamondsCharged=${e.event.data['diamondsCharged']} '
            'diamondBalance=$parsedBalance showTimer=$nextShowTimer '
            'isLowDiamonds=$isLowDiamonds',
          );
          emit(
            state.copyWith(
              diamondBalance: parsedBalance ?? state.diamondBalance,
              showTimer: nextShowTimer,
              lowDiamondNotice: shouldTriggerLowPopup
                  ? state.lowDiamondNotice + 1
                  : state.lowDiamondNotice,
              lowDiamondBalance: shouldTriggerLowPopup
                  ? (parsedBalance ?? _lowDiamondThreshold)
                  : state.lowDiamondBalance,
              lowDiamondRequired: shouldTriggerLowPopup
                  ? _lowDiamondThreshold
                  : state.lowDiamondRequired,
            ),
          );
        }
      case 'call:low_diamonds':
        if (_isFreeCall || state.publisherUid != null) break;
        if (state.status != RealCallStatus.active) break;
        final rawRequired = e.event.data['requiredDiamonds'];
        final rawMessage = e.event.data['message'];
        final parsedBalance = readDiamondBalance(e.event.data);
        if (parsedBalance != null) {
          _onDiamondBalanceUpdated?.call(parsedBalance);
        }
        final parsedRequired = rawRequired is num
            ? rawRequired.toInt()
            : _lowDiamondThreshold;
        if (parsedRequired > 0) _lowDiamondThreshold = parsedRequired;
        final message = rawMessage is String && rawMessage.trim().isNotEmpty
            ? rawMessage.trim()
            : null;
        if (parsedBalance != null && parsedBalance <= 100) {
          _serverShowTimer = true;
        }
        final nextShowTimer = _computeShowTimer(balance: parsedBalance);
        final shouldTriggerLowPopup = !_hasShownLowDiamondPopup;
        if (shouldTriggerLowPopup) {
          _hasShownLowDiamondPopup = true;
        }
        ChatLog.log(
          ChatLog.agora,
          'call:low_diamonds callId=$id diamondBalance=$parsedBalance '
          'requiredDiamonds=$parsedRequired trigger=$shouldTriggerLowPopup',
        );
        if (shouldTriggerLowPopup || parsedBalance != null) {
          emit(
            state.copyWith(
              diamondBalance: parsedBalance ?? state.diamondBalance,
              showTimer: nextShowTimer,
              lowDiamondNotice: shouldTriggerLowPopup
                  ? state.lowDiamondNotice + 1
                  : state.lowDiamondNotice,
              lowDiamondBalance: shouldTriggerLowPopup
                  ? (parsedBalance ?? state.diamondBalance ?? parsedRequired)
                  : state.lowDiamondBalance,
              lowDiamondRequired: shouldTriggerLowPopup
                  ? parsedRequired
                  : state.lowDiamondRequired,
              lowDiamondMessage: shouldTriggerLowPopup
                  ? message
                  : state.lowDiamondMessage,
            ),
          );
        }
      case 'call:emoji':
        if (state.status != RealCallStatus.active) break;
        final reaction = CallEmojiReaction.fromPayload(e.event.data);
        if (reaction == null) break;
        final myId = (_repository.userId ?? '').trim();
        final isOwnEcho =
            reaction.senderRole == 'user' &&
            (reaction.senderId.isEmpty || reaction.senderId == myId);
        if (isOwnEcho) break;
        emit(
          state.copyWith(
            emojiNotice: state.emojiNotice + 1,
            lastEmoji: reaction.emoji,
            lastEmojiFromPartner: reaction.senderRole == 'partner',
          ),
        );
      case 'call:media_state':
        if (state.status != RealCallStatus.active || !_isRealToRealCall) break;
        final payload = e.event.data;
        final eventCallId = '${payload['callId'] ?? ''}'.trim();
        if (eventCallId.isEmpty || eventCallId != _callId) break;
        final senderRole = '${payload['senderRole'] ?? ''}'.trim();
        if (senderRole == 'user') break;
        emit(
          state.copyWith(
            isPartnerCameraOn: payload.containsKey('isCameraOn')
                ? payload['isCameraOn'] == true
                : null,
            isPartnerMicOn: payload.containsKey('isMicOn')
                ? payload['isMicOn'] == true
                : null,
          ),
        );
    }
  }

  /// The partner declined, hung up or dropped while the call was ringing:
  /// the fallback flow starts at once, without waiting for [noAnswerTimeout].
  void _onPartnerCut(Emitter<RealCallState> emit) {
    _noAnswerTimer?.cancel();
    _unanswered = true;
    _partnerCut = true;
    emit(state.copyWith(noAnswerNotice: state.noAnswerNotice + 1));
  }

  /// Joins the Agora channel for [callId] (the caller's `call:accepted`
  /// channel, or the callee's own `call:incoming` one when [channel] is
  /// empty), using the token already stashed in [_token]. Ends the call on
  /// the server and shows the failure message if the engine can't join.
  Future<void> _joinAgoraChannel(
    String callId,
    String channel,
    Emitter<RealCallState> emit,
  ) async {
    emit(state.copyWith(status: RealCallStatus.connecting));
    final joinChannel = channel.isEmpty ? _channel : channel;
    final uid = _uid ?? agoraUidFromId(_repository.userId ?? '');
    ChatLog.log(
      ChatLog.agora,
      'joining channel=$joinChannel uid=$uid callId=$callId '
      'publisherUid=${state.publisherUid}',
    );
    try {
      _joinedEngine = true;
      await _engine.join(channel: joinChannel, token: _token, uid: uid);
      if (emit.isDone || !state.isCallActive || _callId != callId) {
        unawaited(_engine.leave());
        return;
      }
      ChatLog.log(
        ChatLog.agora,
        'engine.join() returned normally for channel=$joinChannel',
      );
    } catch (err, stack) {
      if (emit.isDone || !state.isCallActive || _callId != callId) return;
      ChatLog.failure('joining the Agora channel failed', err, stack);
      ChatLog.log(
        ChatLog.agora,
        'JOIN FAILED channel=$joinChannel uid=$uid error=$err',
      );
      _finish(emit, AppStrings.realCallFailed);
      await _endOnServer(callId);
    }
  }

  /// `call:incoming`: a partner is calling this user. Already on a call
  /// (any status but idle): declined automatically, same as the server's
  /// own "already in a call" rule for `call:start`.
  Future<void> _onIncoming(
    _RealCallIncoming event,
    Emitter<RealCallState> emit,
  ) async {
    final call = event.call;
    if (state.isCallActive || (_isOtherCallActive?.call() ?? false)) {
      ChatLog.log(
        ChatLog.agora,
        'call:incoming callId=${call.callId} while busy: auto-declining',
      );
      unawaited(_respondOnServer(call.callId, false));
      return;
    }
    _cancelRequested = false;
    _cancelSilently = false;
    _unanswered = false;
    _partnerCut = false;
    _wasActive = false;
    _joinedEngine = false;
    _busyWaiting = false;
    _ending = false;
    _serverShowTimer = call.showTimer;
    _hasShownLowDiamondPopup = false;
    _lowDiamondThreshold = 20;
    _continueDecisionTimer?.cancel();
    _continueDecisionTimer = null;
    _freeCall?.callStarting();
    _isFreeCall =
        (call.freeCallSeconds > 0) ||
        (_freeCall?.hasAvailableFreeCall ?? false);
    _freeCallSeconds = _isFreeCall
        ? (call.freeCallSeconds > 0
              ? call.freeCallSeconds
              : freeCallDuration.inSeconds)
        : 0;
    _incomingFreeCallSeconds = call.freeCallSeconds;
    _wasIncoming = true;
    _callId = call.callId;
    _channel = call.channel;
    _token = '';
    _uid = null;
    _intervalSeconds = null;
    ChatLog.log(
      'CALL_REAL',
      'incoming: callId=${call.callId} from=${call.caller.id}',
    );
    ChatLog.log(
      ChatLog.agora,
      'call:incoming -> callId=${call.callId} channel=${call.channel} '
      'callerId=${call.caller.id} callerName=${call.caller.name}',
    );
    final incomingBalance = call.diamondBalance;
    if (incomingBalance != null) {
      _onDiamondBalanceUpdated?.call(incomingBalance);
    }
    emit(
      RealCallState(
        status: RealCallStatus.incoming,
        isFreeCall: _isFreeCall,
        freeCallSeconds: _freeCallSeconds,
        diamondBalance: call.diamondBalance,
        showTimer: _computeShowTimer(
          balance: call.diamondBalance,
          isFreeCall: _isFreeCall,
        ),
        endNotice: state.endNotice,
        offlineDialogNotice: state.offlineDialogNotice,
        busyDialogNotice: state.busyDialogNotice,
        freeTrialStartedNotice: state.freeTrialStartedNotice,
        continueCallNotice: state.continueCallNotice,
        lowDiamondNotice: state.lowDiamondNotice,
        lowDiamondBalance: state.lowDiamondBalance,
        lowDiamondRequired: state.lowDiamondRequired,
        lowDiamondMessage: state.lowDiamondMessage,
        emojiNotice: state.emojiNotice,
        lastEmoji: state.lastEmoji,
        lastEmojiFromPartner: state.lastEmojiFromPartner,
        incomingCallFinishedNotice: state.incomingCallFinishedNotice,
        lastIncomingProfile: state.lastIncomingProfile,
        profile: ProfileModel(
          id: call.caller.id,
          name: call.caller.name,
          avatarUrl: call.caller.avatarUrl,
        ),
      ),
    );
  }

  Future<void> _onAcceptPressed(
    RealCallAcceptPressed event,
    Emitter<RealCallState> emit,
  ) async {
    if (state.status != RealCallStatus.incoming) return;
    final id = _callId;
    if (id == null) return;
    if (!await _ensureMediaPermissions()) {
      ChatLog.log(
        ChatLog.agora,
        'incoming call accept aborted: camera/microphone permission '
        'not granted',
      );
      unawaited(_respondOnServer(id, false));
      _finish(emit, AppStrings.realCallPermissionNeeded);
      return;
    }
    if (emit.isDone || state.status != RealCallStatus.incoming) return;
    ChatLog.log(ChatLog.agora, 'call:respond accept=true callId=$id');
    CallRespondAck ack;
    try {
      ack = await _repository.respondToCall(id, true);
    } catch (e, stack) {
      ChatLog.failure('call:respond failed', e, stack);
      _finish(emit, AppStrings.realCallFailed);
      return;
    }
    if (emit.isDone || !state.isCallActive) return;
    final token = ack.token;
    if (token == null || token.isEmpty) {
      ChatLog.log(ChatLog.error, 'call:respond ack without a token');
      unawaited(_endOnServer(id));
      _finish(emit, AppStrings.realCallFailed);
      return;
    }
    _isFreeCall =
        (_incomingFreeCallSeconds > 0) ||
        (_freeCall?.hasAvailableFreeCall ?? false);
    _freeCallSeconds = _isFreeCall
        ? (_incomingFreeCallSeconds > 0
              ? _incomingFreeCallSeconds
              : freeCallDuration.inSeconds)
        : 0;
    if (ack.showTimer != null) _serverShowTimer = ack.showTimer;
    if (ack.diamondBalance != null) {
      _onDiamondBalanceUpdated?.call(ack.diamondBalance!);
    }
    emit(
      state.copyWith(
        isFreeCall: _isFreeCall,
        freeCallSeconds: _freeCallSeconds,
        diamondBalance: ack.diamondBalance ?? state.diamondBalance,
        showTimer: _computeShowTimer(
          balance: ack.diamondBalance,
          isFreeCall: _isFreeCall,
        ),
      ),
    );
    final ackId = ack.callId;
    if (ackId != null && ackId.isNotEmpty) _callId = ackId;
    final ackChannel = ack.channel;
    if (ackChannel != null && ackChannel.isNotEmpty) _channel = ackChannel;
    if (ack.uid != null) _uid = ack.uid;
    if (ack.intervalSeconds != null) _intervalSeconds = ack.intervalSeconds;
    final activeId = _callId ?? id;
    _token = token;
    await _joinAgoraChannel(activeId, _channel, emit);
  }

  Future<void> _onDeclinePressed(
    RealCallDeclinePressed event,
    Emitter<RealCallState> emit,
  ) async {
    if (state.status != RealCallStatus.incoming) return;
    final id = _callId;
    _finish(emit, '', silent: true);
    if (id != null) await _respondOnServer(id, false);
  }

  /// `call:respond`; failures are logged, not surfaced (declining, or
  /// auto-declining while busy, never needs to be shown as an error).
  Future<void> _respondOnServer(String callId, bool accept) async {
    try {
      await _repository.respondToCall(callId, accept);
    } catch (e, stack) {
      ChatLog.failure('call:respond failed', e, stack);
    }
  }

  void _onEngineEvent(_RealCallEngineEvent e, Emitter<RealCallState> emit) {
    if (!state.isCallActive) return;
    switch (e.event) {
      case RealCallJoined():
        ChatLog.log(ChatLog.agora, 'engine event: local user joined channel');
        if (state.status != RealCallStatus.connecting) return;
        _wasActive = true;
        if (_isFreeCall) {
          unawaited(_freeCall?.markFreeCallUsed(userId: _repository.userId));
        }
        final id = _callId;
        // Emit call:joined for both real and fake-partner calls: the server
        // needs this to start per-minute billing regardless of which path
        // was used to join the channel.
        if (id != null) {
          unawaited(
            _repository.emitJoined(id, intervalSeconds: _intervalSeconds),
          );
        }
        // Sync user's mute / camera state once Agora finishes joining so
        // pre-join toggles are respected.
        if (state.isMuted) {
          unawaited(_engine.setMuted(true));
        }
        if (state.isCameraOff) {
          unawaited(_engine.setVideoEnabled(false));
        }
        if (id != null &&
            _isRealToRealCall &&
            (state.isCameraOff || state.isMuted)) {
          unawaited(
            _repository.sendMediaState(
              callId: id,
              isCameraOn: state.isCameraOff ? false : null,
              isMicOn: state.isMuted ? false : null,
            ),
          );
        }
        emit(
          state.copyWith(
            status: RealCallStatus.active,
            showTimer: _computeShowTimer(),
          ),
        );
        ChatLog.log(
          ChatLog.agora,
          'status → active publisherUid=${state.publisherUid} '
          'remoteUid=${state.remoteUid} '
          '(remote video will show when remoteUid or publisherUid is set)',
        );
        _ticker?.cancel();
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!isClosed) add(const _RealCallTick());
        });
        // Maintains for 30 s on first free call (auto-end with no Continue
        // dialog), else prompts to continue at 59 s.
        _startActiveDurationTimer();
      case RealCallRemoteJoined(:final uid):
        ChatLog.log(ChatLog.agora, 'engine event: remote partner joined uid=$uid');
        ChatLog.log(
          ChatLog.agora,
          'RealCallRemoteJoined uid=$uid '
          'publisherUid=${state.publisherUid} status=${state.status.name} '
          '→ remoteUid set, remote video should render',
        );
        emit(state.copyWith(remoteUid: uid));
      case RealCallRemoteLeft(:final uid):
        ChatLog.log(ChatLog.agora, 'engine event: remote partner left uid=$uid');
        if (state.status == RealCallStatus.active &&
            state.publisherUid == null &&
            (state.remoteUid == null || state.remoteUid == uid)) {
          final id = _callId;
          final seconds = state.seconds;
          _finish(emit, _endedMessage('hangup', seconds));
          if (id != null) unawaited(_endOnServer(id));
        } else {
          emit(state.copyWith(clearRemote: true));
        }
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
  ) => _endCall(emit);

  Future<void> _endCall(
    Emitter<RealCallState> emit, {
    bool suppressPostCallContinue = false,
  }) async {
    if (!state.isCallActive || _ending) return;
    _ending = true;
    _continueDecisionTimer?.cancel();
    _continueDecisionTimer = null;
    if (_busyWaiting) {
      _noAnswerTimer?.cancel();
      _finish(
        emit,
        AppStrings.realCallCancelled,
        suppressPostCallContinue: suppressPostCallContinue,
      );
      return;
    }
    final id = _callId;
    if (id == null) {
      // call:start is still waiting for its ack.
      _cancelRequested = true;
      _ending = false;
      return;
    }
    // Already unanswered: close at once, so a fallback answer arriving while
    // `call:end` is pending cannot reopen anything.
    if (_unanswered) {
      final partnerCut = _partnerCut;
      _finish(
        emit,
        AppStrings.realCallCancelled,
        suppressPostCallContinue: suppressPostCallContinue,
      );
      if (!partnerCut) await _endOnServer(id);
      return;
    }
    final partnerCut = _partnerCut;
    final seconds = state.seconds;
    final wasActive = state.status == RealCallStatus.active;
    _finish(
      emit,
      wasActive
          ? _endedMessage('hangup', seconds)
          : AppStrings.realCallCancelled,
      suppressPostCallContinue: suppressPostCallContinue,
    );
    if (!partnerCut) await _endOnServer(id);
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
    if (_busyWaiting) {
      _noAnswerTimer?.cancel();
      _finish(emit, '', silent: true);
      return;
    }
    final id = _callId;
    if (id == null) {
      // call:start is still waiting for its ack.
      _cancelRequested = true;
      _cancelSilently = true;
      return;
    }
    // Closed first, so the video call that replaces this one (and the next
    // tap) never waits for the `call:end` ack. When event.upgraded is true,
    // the backend upgraded this same callId inside /agora-token, so sending
    // call:end here would immediately kill the live Direct Video call.
    final partnerCut = _partnerCut;
    _finish(emit, '', silent: true);
    if (!partnerCut && !event.upgraded) await _endOnServer(id);
  }

  /// `call:end` must be sent even when the channel is left locally: it
  /// stops billing and tells the partner.
  Future<void> _endOnServer(String callId) async {
    try {
      final balance = await _repository.endCall(callId);
      if (balance != null) {
        _onDiamondBalanceUpdated?.call(balance);
      }
    } catch (e, stack) {
      ChatLog.failure('call:end failed', e, stack);
    } finally {
      _onBalanceRefreshRequested?.call();
    }
  }

  bool get _isRealToRealCall =>
      (state.profile?.isReal ?? false) && state.publisherUid == null;

  Future<void> _onMuteToggled(
    RealCallMuteToggled event,
    Emitter<RealCallState> emit,
  ) async {
    final muted = !state.isMuted;
    emit(state.copyWith(isMuted: muted));
    await _engine.setMuted(muted);
    final id = _callId;
    if (id != null &&
        state.status == RealCallStatus.active &&
        _isRealToRealCall) {
      unawaited(_repository.sendMediaState(callId: id, isMicOn: !muted));
    }
  }

  Future<void> _onCameraToggled(
    RealCallCameraToggled event,
    Emitter<RealCallState> emit,
  ) async {
    if (state.status != RealCallStatus.active) return;
    final next = !state.isCameraOff;
    emit(state.copyWith(isCameraOff: next));
    await _engine.setVideoEnabled(!next);
    final id = _callId;
    if (id != null && _isRealToRealCall) {
      unawaited(_repository.sendMediaState(callId: id, isCameraOn: !next));
    }
  }

  static String _endedMessage(String reason, int seconds) {
    final m = '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return switch (reason) {
      'out_of_diamonds' => AppStrings.realCallOutOfDiamonds,
      'connection_lost' => AppStrings.realCallConnectionLost,
      _ => '${AppStrings.realCallEnded} · $m',
    };
  }

  void _startActiveDurationTimer() {
    _autoEndTimer?.cancel();
    _autoEndTimer = null;
    if (!_isFreeCall) {
      // Paid real calls (isReal: true) must NOT run a local 59s timer or
      // show a Continue Call popup at 0:59; only backend `call:low_diamonds`
      // (`diamondBalance <= 20`) or `call:ended` prompts/ends the call.
      return;
    }
    _autoEndTimer = Timer(freeCallDuration, () {
      if (isClosed) return;
      add(const RealCallEndPressed());
    });
  }

  void _onDurationReached(
    _RealCallDurationReached event,
    Emitter<RealCallState> emit,
  ) {
    if (!state.isCallActive || state.status != RealCallStatus.active) return;
    if (_isFreeCall) {
      add(const RealCallEndPressed());
    }
  }

  void _onContinueCheckStarted(
    RealCallContinueCheckStarted event,
    Emitter<RealCallState> emit,
  ) {
    _continueDecisionTimer?.cancel();
    _continueDecisionTimer = null;
  }

  void _onContinueConfirmed(
    RealCallContinueConfirmed event,
    Emitter<RealCallState> emit,
  ) {
    if (!state.isCallActive || state.status != RealCallStatus.active) return;
    _continueDecisionTimer?.cancel();
    _continueDecisionTimer = null;
    _startActiveDurationTimer();
  }

  Future<void> _onContinueDeclined(
    RealCallContinueDeclined event,
    Emitter<RealCallState> emit,
  ) => _endCall(emit, suppressPostCallContinue: true);

  Future<void> _onContinueTimedOut(
    _RealCallContinueTimedOut event,
    Emitter<RealCallState> emit,
  ) => _endCall(emit, suppressPostCallContinue: true);

  void _onDiamondBalanceSynced(
    RealCallDiamondBalanceSynced event,
    Emitter<RealCallState> emit,
  ) {
    if (!state.isCallActive) return;
    _serverShowTimer = null;
    if (event.diamondBalance > _lowDiamondThreshold) {
      _hasShownLowDiamondPopup = false;
    }
    emit(
      state.copyWith(
        diamondBalance: event.diamondBalance,
        showTimer: _computeShowTimer(balance: event.diamondBalance),
      ),
    );
  }

  void _onLowDiamondDismissed(
    RealCallLowDiamondDismissed event,
    Emitter<RealCallState> emit,
  ) {
    if (!state.isCallActive || state.status != RealCallStatus.active) return;
    final id = _callId;
    if (id == null) return;
    ChatLog.log(ChatLog.agora, 'call:decline_continue callId=$id');
    unawaited(_repository.declineContinue(id));
  }

  void _onEmojiSent(
    RealCallEmojiSent event,
    Emitter<RealCallState> emit,
  ) {
    if (!state.isCallActive || state.status != RealCallStatus.active) return;
    final id = _callId;
    if (id == null) return;
    final now = DateTime.now();
    final last = _lastEmojiSentAt;
    if (last != null &&
        now.difference(last) < const Duration(milliseconds: 300)) {
      return;
    }
    _lastEmojiSentAt = now;
    emit(
      state.copyWith(
        emojiNotice: state.emojiNotice + 1,
        lastEmoji: event.emoji.emoji,
        lastEmojiFromPartner: false,
      ),
    );
    unawaited(
      _repository.sendCallEmoji(
        callId: id,
        emojiId: event.emoji.id,
        emoji: event.emoji.emoji,
      ),
    );
  }

  /// Back to idle: media stopped, the screen closes. [message] is shown
  /// unless [silent] (the call went unanswered and a fallback video, or
  /// "The Host is Busy", is shown in its place instead).
  void _finish(
    Emitter<RealCallState> emit,
    String message, {
    bool silent = false,
    bool offlineDialog = false,
    bool busyDialog = false,
    bool suppressPostCallContinue = false,
    String? endReason,
    bool? endedWasFreeTrial,
  }) {
    final lastProfile = state.profile;
    final wasActive = _wasActive;
    final wasFree = endedWasFreeTrial ?? _isFreeCall;
    final wasIncoming = _wasIncoming;
    _ticker?.cancel();
    _ticker = null;
    _autoEndTimer?.cancel();
    _autoEndTimer = null;
    _continueDecisionTimer?.cancel();
    _continueDecisionTimer = null;
    _ending = false;
    _serverShowTimer = null;
    _hasShownLowDiamondPopup = false;
    _lowDiamondThreshold = 20;
    _lastEmojiSentAt = null;
    _noAnswerTimer?.cancel();
    _noAnswerTimer = null;
    final hadJoinedEngine =
        _joinedEngine ||
        state.status == RealCallStatus.active ||
        state.status == RealCallStatus.connecting;
    _unanswered = false;
    _partnerCut = false;
    _wasActive = false;
    _joinedEngine = false;
    _busyWaiting = false;
    _isFreeCall = false;
    _freeCallSeconds = 0;
    _incomingFreeCallSeconds = 0;
    _wasIncoming = false;
    _callId = null;
    _uid = null;
    _intervalSeconds = null;
    // Only leave the shared engine when this bloc actually called join();
    // otherwise cancelling a ringing call for fallback aborts
    // VideoCallScreen's concurrent joinDirectVideo / joinAsViewer.
    if (hadJoinedEngine) unawaited(_engine.leave());
    ChatLog.log('CALL_REAL', 'finished: ${silent ? 'fallback (no answer)' : message}');
    ChatLog.log(
      ChatLog.agora,
      'call finished: ${silent ? 'fallback (no answer)' : message}',
    );
    emit(
      RealCallState(
        endNotice: silent ? state.endNotice : state.endNotice + 1,
        endMessage: silent ? null : message,
        offlineDialogNotice: offlineDialog
            ? state.offlineDialogNotice + 1
            : state.offlineDialogNotice,
        busyDialogNotice: busyDialog
            ? state.busyDialogNotice + 1
            : state.busyDialogNotice,
        lastDialogProfile: (offlineDialog || busyDialog) ? lastProfile : null,
        lastCallWasActive: wasActive,
        freeTrialStartedNotice: state.freeTrialStartedNotice,
        lastEndReason: endReason,
        lastEndWasFreeTrial: wasFree,
        continueCallNotice: state.continueCallNotice,
        suppressPostCallContinue: suppressPostCallContinue,
        lowDiamondNotice: state.lowDiamondNotice,
        lowDiamondBalance: state.lowDiamondBalance,
        lowDiamondRequired: state.lowDiamondRequired,
        lowDiamondMessage: state.lowDiamondMessage,
        emojiNotice: state.emojiNotice,
        lastEmoji: state.lastEmoji,
        lastEmojiFromPartner: state.lastEmojiFromPartner,
        incomingCallFinishedNotice: wasIncoming && lastProfile != null
            ? state.incomingCallFinishedNotice + 1
            : state.incomingCallFinishedNotice,
        lastIncomingProfile: wasIncoming && lastProfile != null
            ? lastProfile
            : state.lastIncomingProfile,
      ),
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
    _unanswered = true;
    emit(state.copyWith(noAnswerNotice: state.noAnswerNotice + 1));
  }

  @override
  Future<void> close() async {
    _ticker?.cancel();
    _autoEndTimer?.cancel();
    _continueDecisionTimer?.cancel();
    _noAnswerTimer?.cancel();
    for (final s in _subscriptions) {
      await s.cancel();
    }
    final id = _callId;
    if (id != null && !_partnerCut) {
      if (state.status == RealCallStatus.incoming) {
        // Never answered: decline it, not call:end (it was never ongoing).
        unawaited(_respondOnServer(id, false));
      } else {
        // Leaving while a call is on: tell the server (it stops billing).
        unawaited(_endOnServer(id));
      }
    }
    // The engine is shared (owned by the app), so only leave the channel.
    await _engine.leave();
    return super.close();
  }
}
