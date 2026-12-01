part of 'video_call_bloc.dart';

class VideoCallState extends Equatable {
  const VideoCallState({
    this.elapsedSeconds = 0,
    this.isMuted = false,
    this.isCameraOn = true,
    this.lastGift,
    this.showGiftBanner = false,
    this.hasEnded = false,
  });

  final int elapsedSeconds;
  final bool isMuted;
  final bool isCameraOn;
  final GiftRecord? lastGift;
  final bool showGiftBanner;
  final bool hasEnded;

  /// Talk time this call adds to today's KPI, in whole minutes (rounded up).
  int get kpiMinutes => (elapsedSeconds / 60).ceil();

  VideoCallState copyWith({
    int? elapsedSeconds,
    bool? isMuted,
    bool? isCameraOn,
    GiftRecord? lastGift,
    bool? showGiftBanner,
    bool? hasEnded,
  }) => VideoCallState(
    elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
    isMuted: isMuted ?? this.isMuted,
    isCameraOn: isCameraOn ?? this.isCameraOn,
    lastGift: lastGift ?? this.lastGift,
    showGiftBanner: showGiftBanner ?? this.showGiftBanner,
    hasEnded: hasEnded ?? this.hasEnded,
  );

  @override
  List<Object?> get props => [
    elapsedSeconds,
    isMuted,
    isCameraOn,
    lastGift,
    showGiftBanner,
    hasEnded,
  ];
}
