part of 'real_call_bloc.dart';

/// idle: no call; starting: `call:start` sent; ringing: waiting for the
/// partner; incoming: a partner is calling this user, waiting for
/// Accept/Decline; connecting: accepted, joining the Agora channel; active:
/// in the channel.
enum RealCallStatus { idle, starting, ringing, incoming, connecting, active }

class RealCallState extends Equatable {
  const RealCallState({
    this.status = RealCallStatus.idle,
    this.profile,
    this.remoteUid,
    this.publisherUid,
    this.seconds = 0,
    this.isMuted = false,
    this.endNotice = 0,
    this.endMessage,
    this.noAnswerNotice = 0,
    this.diamondBalance,
  });

  final RealCallStatus status;

  /// The partner of the call on screen; null when idle.
  final ProfileModel? profile;

  /// The partner's Agora uid once they are in the channel.
  final int? remoteUid;

  /// Non-null for fake-partner calls: the UID the cloud publisher joins
  /// with (received in the `call:start` ack as `publisherUid`).  The call
  /// screen uses this to render the remote video even before a
  /// `RealCallRemoteJoined` event arrives.
  final int? publisherUid;

  /// Time in the channel (shown on the call screen).
  final int seconds;
  final bool isMuted;

  /// New each time a call ended; [endMessage] says how (declined, no
  /// answer, ended, an error...).
  final int endNotice;
  final String? endMessage;

  /// New each time a real call goes unanswered for 10 s: the connecting
  /// screen stays up while the video API is asked for a fallback video.
  final int noAnswerNotice;

  /// The balance from the latest `call:diamonds_deducted` this call (null
  /// until the first minute is billed). Reset to null once the call ends.
  final int? diamondBalance;

  bool get isCallActive => status != RealCallStatus.idle;

  RealCallState copyWith({
    RealCallStatus? status,
    ProfileModel? profile,
    int? remoteUid,
    bool clearRemote = false,
    int? publisherUid,
    int? seconds,
    bool? isMuted,
    int? noAnswerNotice,
    int? diamondBalance,
  }) => RealCallState(
    status: status ?? this.status,
    profile: profile ?? this.profile,
    remoteUid: clearRemote ? null : remoteUid ?? this.remoteUid,
    publisherUid: publisherUid ?? this.publisherUid,
    seconds: seconds ?? this.seconds,
    isMuted: isMuted ?? this.isMuted,
    endNotice: endNotice,
    endMessage: endMessage,
    noAnswerNotice: noAnswerNotice ?? this.noAnswerNotice,
    diamondBalance: diamondBalance ?? this.diamondBalance,
  );

  @override
  List<Object?> get props => [
    status,
    profile,
    remoteUid,
    publisherUid,
    seconds,
    isMuted,
    endNotice,
    endMessage,
    noAnswerNotice,
    diamondBalance,
  ];
}
