part of 'discover_video_call_bloc.dart';

sealed class DiscoverVideoCallEvent extends Equatable {
  const DiscoverVideoCallEvent();

  @override
  List<Object?> get props => [];
}

/// The video icon on [profile]'s Discover card was tapped.
class DiscoverVideoCallRequested extends DiscoverVideoCallEvent {
  const DiscoverVideoCallRequested(this.profile);

  final ProfileModel profile;

  @override
  List<Object?> get props => [profile];
}

/// "Watch Ad" in the "Diamonds Ran Out" dialog (no real ad yet).
class DiscoverVideoCallAdWatched extends DiscoverVideoCallEvent {
  const DiscoverVideoCallAdWatched();
}

/// The "Diamonds Ran Out" dialog closed any other way.
class DiscoverVideoCallDialogDismissed extends DiscoverVideoCallEvent {
  const DiscoverVideoCallDialogDismissed();
}

/// End was pressed on the call screen.
class DiscoverVideoCallEnded extends DiscoverVideoCallEvent {
  const DiscoverVideoCallEnded();
}

/// The call screen's timer shows [seconds] (sent to the call log).
class DiscoverVideoCallDurationShown extends DiscoverVideoCallEvent {
  const DiscoverVideoCallDurationShown(this.seconds);

  final int seconds;

  @override
  List<Object?> get props => [seconds];
}

/// The real (Agora) call ended (or never started): Discover calls may start
/// again.
class DiscoverRealCallFinished extends DiscoverVideoCallEvent {
  const DiscoverRealCallFinished();
}

class _DiscoverVideoCallTimedOut extends DiscoverVideoCallEvent {
  const _DiscoverVideoCallTimedOut();
}

class _DiscoverVideoCallLogged extends DiscoverVideoCallEvent {
  const _DiscoverVideoCallLogged();
}
