part of 'incoming_call_bloc.dart';

sealed class IncomingCallEvent extends Equatable {
  const IncomingCallEvent();

  @override
  List<Object?> get props => [];
}

/// Home opened: start the schedule (ignored if already running).
class IncomingCallStarted extends IncomingCallEvent {
  const IncomingCallStarted();
}

class IncomingCallDeclined extends IncomingCallEvent {
  const IncomingCallDeclined();
}

/// Accept: the ringing call turns into a 30-second video call.
class IncomingCallAccepted extends IncomingCallEvent {
  const IncomingCallAccepted();
}

/// "Watch Reward Ad" in the "Diamonds Ran Out" dialog: start the waiting
/// caller's video call (no ad is shown yet).
class IncomingCallRewardGranted extends IncomingCallEvent {
  const IncomingCallRewardGranted();
}

/// The "Diamonds Ran Out" dialog was closed another way (Buy Diamonds,
/// Talk Tomorrow, ×, back): the waiting call ends like a declined one.
class IncomingCallRewardDismissed extends IncomingCallEvent {
  const IncomingCallRewardDismissed();
}

/// "Spend Diamonds & Continue" on the `check-eligibility` dialog (enough
/// diamonds): start the waiting caller's video call.
class IncomingCallDiamondsSpent extends IncomingCallEvent {
  const IncomingCallDiamondsSpent();
}

/// The user pressed End during the video call.
class IncomingCallHungUp extends IncomingCallEvent {
  const IncomingCallHungUp();
}

/// The call screen's timer now shows [seconds]. The call log sends the
/// last value shown when the call ends.
class IncomingCallDurationShown extends IncomingCallEvent {
  const IncomingCallDurationShown(this.seconds);

  final int seconds;

  @override
  List<Object?> get props => [seconds];
}

/// A Discover video call (started from the Call icon) began ([active]) or
/// ended. Incoming calls wait while it is on.
class IncomingCallOtherCallChanged extends IncomingCallEvent {
  const IncomingCallOtherCallChanged({required this.active});

  final bool active;

  @override
  List<Object?> get props => [active];
}

class _VideoCallEnded extends IncomingCallEvent {
  const _VideoCallEnded();
}

class _CallDue extends IncomingCallEvent {
  const _CallDue();
}

class _RingTimedOut extends IncomingCallEvent {
  const _RingTimedOut();
}

/// The call-log API saved a call's outcome.
class _CallLogged extends IncomingCallEvent {
  const _CallLogged();
}
