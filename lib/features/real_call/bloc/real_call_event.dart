part of 'real_call_bloc.dart';

sealed class RealCallEvent extends Equatable {
  const RealCallEvent();

  @override
  List<Object?> get props => [];
}

/// A real call with [profile] should start (the videos API said `real`).
class RealCallRequested extends RealCallEvent {
  const RealCallRequested(this.profile, {this.isFreeCall = false});

  final ProfileModel profile;
  final bool isFreeCall;

  @override
  List<Object?> get props => [profile, isFreeCall];
}

/// End (or cancel while ringing) was pressed.
class RealCallEndPressed extends RealCallEvent {
  const RealCallEndPressed();
}

/// The call went unanswered for 10 s and a fallback video (or "The Host is
/// Busy") is being shown instead: ends the call quietly, with no "call
/// ended" message and no Continue Call dialog (the fallback flow handles
/// both on its own).
///
/// When [upgraded] is true, the backend upgraded this same `callId` into a
/// live Direct Video call inside `POST /api/calls/agora-token`, so the client
/// must NOT emit `call:end` for it.
class RealCallCancelSilently extends RealCallEvent {
  const RealCallCancelSilently({this.upgraded = false});

  final bool upgraded;

  @override
  List<Object?> get props => [upgraded];
}

/// Accept was pressed on an incoming call.
class RealCallAcceptPressed extends RealCallEvent {
  const RealCallAcceptPressed();
}

/// Decline was pressed on an incoming call.
class RealCallDeclinePressed extends RealCallEvent {
  const RealCallDeclinePressed();
}

class RealCallMuteToggled extends RealCallEvent {
  const RealCallMuteToggled();
}

class RealCallCameraToggled extends RealCallEvent {
  const RealCallCameraToggled();
}

class RealCallCameraFlipped extends RealCallEvent {
  const RealCallCameraFlipped();
}

/// A partner is calling this user (`call:incoming`).
class _RealCallIncoming extends RealCallEvent {
  const _RealCallIncoming(this.call);

  final IncomingCall call;

  @override
  List<Object?> get props => [call.callId];
}

class _RealCallSocketEvent extends RealCallEvent {
  const _RealCallSocketEvent(this.event);

  final CallSocketEvent event;

  @override
  List<Object?> get props => [event.name, event.data];
}

class _RealCallEngineEvent extends RealCallEvent {
  const _RealCallEngineEvent(this.event);

  final RealCallEngineEvent event;
}

class _RealCallTick extends RealCallEvent {
  const _RealCallTick();
}

class _RealCallNoAnswerTimedOut extends RealCallEvent {
  const _RealCallNoAnswerTimedOut();
}

/// Normal 59-second limit reached: prompt the user to Continue or End Call
/// without terminating Agora until the user decides or the dialog times out.
class _RealCallDurationReached extends RealCallEvent {
  const _RealCallDurationReached();
}

/// User tapped "Continue Call" in the dialog; pause the bloc's fallback
/// decision timeout while eligibility check / diamond purchase completes.
class RealCallContinueCheckStarted extends RealCallEvent {
  const RealCallContinueCheckStarted();
}

/// User confirmed continuing the call and passed diamond eligibility.
class RealCallContinueConfirmed extends RealCallEvent {
  const RealCallContinueConfirmed();
}

/// User tapped End Call, dismissed diamond purchase, or dialog timed out.
class RealCallContinueDeclined extends RealCallEvent {
  const RealCallContinueDeclined();
}

/// Internal fallback timer expired in the bloc without a UI decision.
class _RealCallContinueTimedOut extends RealCallEvent {
  const _RealCallContinueTimedOut();
}

/// Syncs an in-call diamond recharge back into [RealCallBloc] so `showTimer`
/// and low-diamond warning state reflect the updated balance immediately.
class RealCallDiamondBalanceSynced extends RealCallEvent {
  const RealCallDiamondBalanceSynced(this.diamondBalance);

  final int diamondBalance;

  @override
  List<Object?> get props => [diamondBalance];
}

/// User tapped the close (`×`) button on the low-diamond warning popup:
/// keeps the current minute running and notifies the backend via
/// `call:decline_continue`.
class RealCallLowDiamondDismissed extends RealCallEvent {
  const RealCallLowDiamondDismissed();
}

/// User tapped a free floating emoji reaction during an active real call.
class RealCallEmojiSent extends RealCallEvent {
  const RealCallEmojiSent(this.emoji);

  final CallEmoji emoji;

  @override
  List<Object?> get props => [emoji];
}
