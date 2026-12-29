part of 'outgoing_call_bloc.dart';

sealed class OutgoingCallEvent extends Equatable {
  const OutgoingCallEvent();

  @override
  List<Object?> get props => [];
}

/// Kicks the call off: `call:start`, then ringing.
class OutgoingCallStarted extends OutgoingCallEvent {
  const OutgoingCallStarted();
}

/// Cancel (while ringing) or End (in the call).
class OutgoingCallHangUpRequested extends OutgoingCallEvent {
  const OutgoingCallHangUpRequested();
}

class OutgoingCallMuteToggled extends OutgoingCallEvent {
  const OutgoingCallMuteToggled();
}

class OutgoingCallCameraToggled extends OutgoingCallEvent {
  const OutgoingCallCameraToggled();
}

class OutgoingCallSpeakerToggled extends OutgoingCallEvent {
  const OutgoingCallSpeakerToggled();
}

class OutgoingCallCameraFlipped extends OutgoingCallEvent {
  const OutgoingCallCameraFlipped();
}

/// Sends a free floating emoji reaction during an ongoing call.
class OutgoingCallEmojiSent extends OutgoingCallEvent {
  const OutgoingCallEmojiSent(this.emoji);
  final CallEmojiItem emoji;

  @override
  List<Object?> get props => [emoji];
}

// Internal: socket events, engine events and timers.

class _OutgoingAccepted extends OutgoingCallEvent {
  const _OutgoingAccepted(this.accepted);
  final CallAccepted accepted;

  @override
  List<Object?> get props => [accepted];
}

class _OutgoingDeclined extends OutgoingCallEvent {
  const _OutgoingDeclined(this.callId);
  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _OutgoingMissed extends OutgoingCallEvent {
  const _OutgoingMissed(this.callId);
  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _OutgoingEnded extends OutgoingCallEvent {
  const _OutgoingEnded(this.ended);
  final EndedCall ended;

  @override
  List<Object?> get props => [ended];
}

class _OutgoingRingExpired extends OutgoingCallEvent {
  const _OutgoingRingExpired();
}

class _OutgoingGraceExpired extends OutgoingCallEvent {
  const _OutgoingGraceExpired();
}

/// The remote user left the channel and no `call:ended` followed.
class _OutgoingRemoteGone extends OutgoingCallEvent {
  const _OutgoingRemoteGone(this.callId, {this.dropped = true});
  final String callId;
  final bool dropped;

  @override
  List<Object?> get props => [callId, dropped];
}

class _OutgoingEngineEvent extends OutgoingCallEvent {
  const _OutgoingEngineEvent(this.event);
  final VideoEngineEvent event;

  @override
  List<Object?> get props => [event];
}

class _OutgoingTicked extends OutgoingCallEvent {
  const _OutgoingTicked();
}

class _OutgoingEarningCredited extends OutgoingCallEvent {
  const _OutgoingEarningCredited(this.credit);
  final CallEarningCredited credit;

  @override
  List<Object?> get props => [credit];
}

class _OutgoingEmojisLoaded extends OutgoingCallEvent {
  const _OutgoingEmojisLoaded(this.emojis);
  final List<CallEmojiItem> emojis;

  @override
  List<Object?> get props => [emojis];
}

class _OutgoingEmojiReceived extends OutgoingCallEvent {
  const _OutgoingEmojiReceived(this.reaction);
  final CallEmojiReaction reaction;

  @override
  List<Object?> get props => [reaction];
}

class _OutgoingMediaStateReceived extends OutgoingCallEvent {
  const _OutgoingMediaStateReceived(this.mediaState);
  final CallMediaState mediaState;

  @override
  List<Object?> get props => [mediaState];
}
