part of 'call_bloc.dart';

sealed class CallEvent extends Equatable {
  const CallEvent();

  @override
  List<Object?> get props => [];
}

/// Accept on the incoming-call screen.
class CallAcceptRequested extends CallEvent {
  const CallAcceptRequested();
}

/// Decline on the incoming-call screen.
class CallDeclineRequested extends CallEvent {
  const CallDeclineRequested();
}

/// End on the video call screen.
class CallHangUpRequested extends CallEvent {
  const CallHangUpRequested();
}

class CallMuteToggled extends CallEvent {
  const CallMuteToggled();
}

class CallCameraToggled extends CallEvent {
  const CallCameraToggled();
}

class CallSpeakerToggled extends CallEvent {
  const CallSpeakerToggled();
}

class CallCameraFlipped extends CallEvent {
  const CallCameraFlipped();
}

/// Sends a free floating emoji reaction during an ongoing call.
class CallEmojiSent extends CallEvent {
  const CallEmojiSent(this.emoji);
  final CallEmojiItem emoji;

  @override
  List<Object?> get props => [emoji];
}

// Internal: socket events, engine events and timers.

class _CallIncoming extends CallEvent {
  const _CallIncoming(this.call);
  final IncomingCall call;

  @override
  List<Object?> get props => [call];
}

class _CallMissed extends CallEvent {
  const _CallMissed(this.callId);
  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallEnded extends CallEvent {
  const _CallEnded(this.ended);
  final EndedCall ended;

  @override
  List<Object?> get props => [ended];
}

class _CallEngineEvent extends CallEvent {
  const _CallEngineEvent(this.event);
  final VideoEngineEvent event;

  @override
  List<Object?> get props => [event];
}

class _CallTicked extends CallEvent {
  const _CallTicked();
}

/// No answer, `call:missed` or `call:ended` arrived for [callId] in time.
class _CallRingExpired extends CallEvent {
  const _CallRingExpired(this.callId);
  final String callId;

  @override
  List<Object?> get props => [callId];
}

/// The caller left the channel and no `call:ended` followed.
class _CallRemoteGone extends CallEvent {
  const _CallRemoteGone(this.callId, {this.dropped = true});
  final String callId;
  final bool dropped;

  @override
  List<Object?> get props => [callId, dropped];
}

class _CallEarningCredited extends CallEvent {
  const _CallEarningCredited(this.credit);
  final CallEarningCredited credit;

  @override
  List<Object?> get props => [credit];
}

class _CallEmojisLoaded extends CallEvent {
  const _CallEmojisLoaded(this.emojis);
  final List<CallEmojiItem> emojis;

  @override
  List<Object?> get props => [emojis];
}

class _CallEmojiReceived extends CallEvent {
  const _CallEmojiReceived(this.reaction);
  final CallEmojiReaction reaction;

  @override
  List<Object?> get props => [reaction];
}

class _CallMediaStateReceived extends CallEvent {
  const _CallMediaStateReceived(this.mediaState);
  final CallMediaState mediaState;

  @override
  List<Object?> get props => [mediaState];
}
