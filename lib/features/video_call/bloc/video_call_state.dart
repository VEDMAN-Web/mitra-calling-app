part of 'video_call_bloc.dart';

enum VideoCallStatus { initial, loading, ready, failure }

class VideoCallState extends Equatable {
  const VideoCallState({
    this.status = VideoCallStatus.initial,
    this.videoUrl,
    this.errorMessage,
  });

  final VideoCallStatus status;

  /// Playable URL of the partner's first video.
  final String? videoUrl;
  final String? errorMessage;

  @override
  List<Object?> get props => [status, videoUrl, errorMessage];
}
