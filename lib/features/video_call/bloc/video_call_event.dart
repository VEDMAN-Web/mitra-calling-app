part of 'video_call_bloc.dart';

sealed class VideoCallEvent extends Equatable {
  const VideoCallEvent();

  @override
  List<Object?> get props => [];
}

/// The call screen opened: fetch the partner's video.
class VideoCallStarted extends VideoCallEvent {
  const VideoCallStarted();
}

/// The partner's video started playing (sends the "watched" report once).
class VideoCallVideoPlaying extends VideoCallEvent {
  const VideoCallVideoPlaying();
}
