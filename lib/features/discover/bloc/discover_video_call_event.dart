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

/// "Watch Ad" in the "Diamonds Ran Out" dialog (no real ad yet). No longer
/// reachable: every call now connects directly through Agora or shows
/// "The Host is Busy", never this dialog.
class DiscoverVideoCallAdWatched extends DiscoverVideoCallEvent {
  const DiscoverVideoCallAdWatched();
}

/// The "Diamonds Ran Out" dialog closed any other way. No longer
/// reachable, for the same reason as [DiscoverVideoCallAdWatched].
class DiscoverVideoCallDialogDismissed extends DiscoverVideoCallEvent {
  const DiscoverVideoCallDialogDismissed();
}

/// An automatic incoming recorded-video call was accepted by the user:
/// executes the existing Recorded Video Call screen (`VideoCallScreen`)
/// directly without the Discover Call Button socket handshake.
class DiscoverRecordedCallAccepted extends DiscoverVideoCallEvent {
  const DiscoverRecordedCallAccepted(this.profile, {this.isFreeCall = false});

  final ProfileModel profile;
  final bool isFreeCall;

  @override
  List<Object?> get props => [profile, isFreeCall];
}

/// The video call screen closes: End was pressed or the video finished.
class DiscoverVideoCallEnded extends DiscoverVideoCallEvent {
  const DiscoverVideoCallEnded({this.allVideosWatched = false});

  final bool allVideosWatched;

  @override
  List<Object?> get props => [allVideosWatched];
}

/// The partner's video actually started playing (sends "watched" once).
class DiscoverVideoCallPlaybackStarted extends DiscoverVideoCallEvent {
  const DiscoverVideoCallPlaybackStarted();
}

/// The player could not open the partner's video.
class DiscoverVideoCallPlaybackFailed extends DiscoverVideoCallEvent {
  const DiscoverVideoCallPlaybackFailed({
    this.noUnwatchedVideos = false,
    this.insufficientDiamonds = false,
    this.errorMessage,
  });

  final bool noUnwatchedVideos;
  final bool insufficientDiamonds;
  final String? errorMessage;

  @override
  List<Object?> get props => [
    noUnwatchedVideos,
    insufficientDiamonds,
    errorMessage,
  ];
}

/// The call screen's timer shows [seconds]. No longer reachable, for the
/// same reason as [DiscoverVideoCallEnded].
class DiscoverVideoCallDurationShown extends DiscoverVideoCallEvent {
  const DiscoverVideoCallDurationShown(this.seconds);

  final int seconds;

  @override
  List<Object?> get props => [seconds];
}

/// The real (Agora) call ended (or never started): Discover calls may start
/// again. [wasActive] is true only when the call actually connected.
class DiscoverRealCallFinished extends DiscoverVideoCallEvent {
  const DiscoverRealCallFinished({this.wasActive = true});

  final bool wasActive;

  @override
  List<Object?> get props => [wasActive];
}

/// [profile]'s real (Agora) call went unanswered for 10 s: the fallback
/// videos API decides what shows instead.
class DiscoverVideoCallFallbackRequested extends DiscoverVideoCallEvent {
  const DiscoverVideoCallFallbackRequested(this.profile);

  final ProfileModel profile;

  @override
  List<Object?> get props => [profile];
}

/// "Watch Ad to Continue" on the Continue Call dialog shown after a real
/// call ended: reconnects the same (already known real) partner directly
/// through Agora.
class DiscoverVideoCallContinueRequested extends DiscoverVideoCallEvent {
  const DiscoverVideoCallContinueRequested();
}

/// The Continue Call dialog closed without the ad (Buy Diamonds, Talk
/// Tomorrow, or the close button): nothing more happens with that partner.
class DiscoverVideoCallContinueDismissed extends DiscoverVideoCallEvent {
  const DiscoverVideoCallContinueDismissed();
}
