part of 'real_call_bloc.dart';

sealed class RealCallEvent extends Equatable {
  const RealCallEvent();

  @override
  List<Object?> get props => [];
}

/// A real call with [profile] should start (the videos API said `real`).
class RealCallRequested extends RealCallEvent {
  const RealCallRequested(this.profile);

  final ProfileModel profile;

  @override
  List<Object?> get props => [profile];
}

/// End (or cancel while ringing) was pressed.
class RealCallEndPressed extends RealCallEvent {
  const RealCallEndPressed();
}

/// The call went unanswered for 10 s and a fallback video (or "The Host is
/// Busy") is being shown instead: ends the call quietly, with no "call
/// ended" message and no Continue Call dialog (the fallback flow handles
/// both on its own).
class RealCallCancelSilently extends RealCallEvent {
  const RealCallCancelSilently();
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
