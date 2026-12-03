part of 'real_call_bloc.dart';

/// idle: no call; starting: `call:start` sent; ringing: waiting for the
/// partner; connecting: accepted, joining the Agora channel; active: in the
/// channel.
enum RealCallStatus { idle, starting, ringing, connecting, active }

class RealCallState extends Equatable {
  const RealCallState({
    this.status = RealCallStatus.idle,
    this.profile,
    this.remoteUid,
    this.seconds = 0,
    this.isMuted = false,
    this.endNotice = 0,
    this.endMessage,
    this.noAnswerNotice = 0,
  });

  final RealCallStatus status;

  /// The partner of the call on screen; null when idle.
  final ProfileModel? profile;

  /// The partner's Agora uid once they are in the channel.
  final int? remoteUid;

  /// Time in the channel (shown on the call screen).
  final int seconds;
  final bool isMuted;

  /// New each time a call ended; [endMessage] says how (declined, no
  /// answer, ended, an error...).
  final int endNotice;
  final String? endMessage;

  /// New each time a VIP real call goes unanswered for 10 s: the connecting
  /// screen stays up while the video API is asked for a fallback video.
  final int noAnswerNotice;

  bool get isCallActive => status != RealCallStatus.idle;

  RealCallState copyWith({
    RealCallStatus? status,
    ProfileModel? profile,
    int? remoteUid,
    bool clearRemote = false,
    int? seconds,
    bool? isMuted,
    int? noAnswerNotice,
  }) => RealCallState(
    status: status ?? this.status,
    profile: profile ?? this.profile,
    remoteUid: clearRemote ? null : remoteUid ?? this.remoteUid,
    seconds: seconds ?? this.seconds,
    isMuted: isMuted ?? this.isMuted,
    endNotice: endNotice,
    endMessage: endMessage,
    noAnswerNotice: noAnswerNotice ?? this.noAnswerNotice,
  );

  @override
  List<Object?> get props => [
    status,
    profile,
    remoteUid,
    seconds,
    isMuted,
    endNotice,
    endMessage,
    noAnswerNotice,
  ];
}
