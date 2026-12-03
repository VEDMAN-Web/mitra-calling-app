part of 'incoming_call_bloc.dart';

class IncomingCallState extends Equatable {
  const IncomingCallState({
    this.call,
    this.videoCall,
    this.videoIndex = 0,
    this.videoDuration = Duration.zero,
    this.isPreparing = false,
    this.limitNotice = 0,
    this.freeCallNotice = 0,
    this.pendingCall,
    this.callLogNotice = 0,
    this.videos,
    this.hostBusyNotice = 0,
    this.isFreeCall = false,
    this.hasEnoughDiamonds = false,
    this.eligibilityNotice = 0,
  });

  /// [videoCall] is the app's one free first call (no payment dialog
  /// before or after it).
  final bool isFreeCall;

  /// The caller's videos fetched on Accept, for [pendingCall] /
  /// [videoCall]: the call screen plays them without a second request.
  final PartnerVideosResponse? videos;

  /// New each time Accept found no playable video: "The Host is Busy".
  final int hostBusyNotice;

  /// Non-zero (and new each time) when a call's outcome was saved by the
  /// call-log API: the chat list reloads to show it.
  final int callLogNotice;

  /// The profile that is calling right now; null when no call is ringing.
  final ProfileModel? call;

  /// The partner of the accepted video call in progress, if any.
  final ProfileModel? videoCall;

  /// Which of the partner's videos this call plays (call 1 -> 0, 2 -> 1,
  /// 3 -> 2) and how long it lasts before ending by itself.
  final int videoIndex;
  final Duration videoDuration;

  /// Non-zero (and new each time) when Accept was refused because today's
  /// video-call limit is used up: the UI shows the limit dialog.
  final int limitNotice;

  /// Non-zero (and new each time) when Accept was refused because the one
  /// free video call was already used: the UI shows the diamonds dialog.
  final int freeCallNotice;

  /// The caller whose Accept opened the "Diamonds Ran Out" dialog, waiting
  /// for the user's choice there; null otherwise.
  final ProfileModel? pendingCall;

  /// The `check-eligibility` API's answer for [pendingCall], read when
  /// [eligibilityNotice] opens its dialog.
  final bool hasEnoughDiamonds;

  /// Non-zero (and new each time) when Accept's `check-eligibility` call
  /// answered and [pendingCall] is waiting for "Spend"/"Buy Diamonds" or
  /// "Watch Reward Ad".
  final int eligibilityNotice;

  /// A profile is being fetched for the next call.
  final bool isPreparing;

  /// A call is ringing, on screen, or waiting in the "Diamonds Ran Out"
  /// dialog: no other call may start meanwhile.
  bool get isCallActive =>
      call != null || videoCall != null || pendingCall != null;

  IncomingCallState copyWith({
    ProfileModel? call,
    bool? isPreparing,
    int? callLogNotice,
  }) => IncomingCallState(
    call: call ?? this.call,
    videoCall: videoCall,
    videoIndex: videoIndex,
    videoDuration: videoDuration,
    isPreparing: isPreparing ?? this.isPreparing,
    pendingCall: pendingCall,
    callLogNotice: callLogNotice ?? this.callLogNotice,
    videos: videos,
    isFreeCall: isFreeCall,
  );

  @override
  List<Object?> get props => [
    call,
    videoCall,
    videoIndex,
    videoDuration,
    isPreparing,
    limitNotice,
    freeCallNotice,
    pendingCall,
    callLogNotice,
    videos,
    hostBusyNotice,
    isFreeCall,
    hasEnoughDiamonds,
    eligibilityNotice,
  ];
}
