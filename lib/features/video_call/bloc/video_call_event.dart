part of 'video_call_bloc.dart';

sealed class VideoCallEvent extends Equatable {
  const VideoCallEvent();

  @override
  List<Object?> get props => [];
}

class VideoCallStarted extends VideoCallEvent {
  const VideoCallStarted();
}

class VideoCallTicked extends VideoCallEvent {
  const VideoCallTicked();
}

class VideoCallGiftReceived extends VideoCallEvent {
  const VideoCallGiftReceived(this.gift);
  final GiftRecord gift;

  @override
  List<Object?> get props => [gift];
}

/// Shows / hides the last gift banner.
class VideoCallGiftsTapped extends VideoCallEvent {
  const VideoCallGiftsTapped();
}

class VideoCallMuteToggled extends VideoCallEvent {
  const VideoCallMuteToggled();
}

class VideoCallCameraToggled extends VideoCallEvent {
  const VideoCallCameraToggled();
}

class VideoCallEnded extends VideoCallEvent {
  const VideoCallEnded();
}
