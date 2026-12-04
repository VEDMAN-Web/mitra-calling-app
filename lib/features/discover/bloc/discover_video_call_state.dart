part of 'discover_video_call_bloc.dart';

class DiscoverVideoCallState extends Equatable {
  const DiscoverVideoCallState({
    this.videoCall,
    this.pendingProfile,
    this.checkingProfile,
    this.videos,
    this.videoDuration = const Duration(seconds: 30),
    this.accessNotice = 0,
    this.busyNotice = 0,
    this.callLogNotice = 0,
    this.discoverRefreshNotice = 0,
    this.isFreeCall = false,
    this.realCall,
    this.continuePrompt,
    this.continueNotice = 0,
    this.cancelRealCallNotice = 0,
    this.hasEnoughDiamonds = false,
  });

  /// No longer set: real calls are billed server-side, with no free-call
  /// perk client-side; kept only so callers that still read it compile.
  final bool isFreeCall;

  /// New each time the Discover list should be refreshed (a video-icon tap
  /// found no real host).
  final int discoverRefreshNotice;

  /// The partner of a real (Agora) call: the tapped profile's `isReal` was
  /// true. The call itself runs in the real-call bloc; this keeps every
  /// other call (and the call icons) off meanwhile. Null when none.
  final ProfileModel? realCall;

  /// The partner whose video call is on screen; null when none (no longer
  /// set: every call is now real or "The Host is Busy", kept only so
  /// callers that still read it keep compiling).
  final ProfileModel? videoCall;

  /// No longer set (the free-call / diamonds dialog before a video call no
  /// longer exists); kept only so callers that still read it compile.
  final ProfileModel? pendingProfile;

  /// The partner a tap or a real-call outcome is being resolved for, so
  /// nothing else may start meanwhile.
  final ProfileModel? checkingProfile;

  /// No longer set (there is no more `/videos` fetch); kept only so
  /// callers that still read it compile.
  final PartnerVideosResponse? videos;

  /// No longer meaningful (paired with [videoCall], which is no longer
  /// set); kept only so callers that still read it compile.
  final Duration videoDuration;

  /// No longer incremented: the free-call / diamonds dialog this opened
  /// (the "Diamonds Ran Out" dialog before a video call) no longer exists.
  final int accessNotice;

  /// The partner waiting for the Continue Call dialog's answer, after a
  /// real call ended; null when none.
  final ProfileModel? continuePrompt;

  /// New each time the Continue Call dialog should open for
  /// [continuePrompt].
  final int continueNotice;

  /// The `check-eligibility` API's answer for [continuePrompt], read when
  /// [continueNotice] opens its dialog.
  final bool hasEnoughDiamonds;

  /// New each time "The Host is Busy" dialog should open (no real host).
  final int busyNotice;

  /// New each time a real (Agora) call that went unanswered must be ended
  /// quietly ("The Host is Busy" takes its place: no "call ended" message,
  /// no Continue Call dialog for it).
  final int cancelRealCallNotice;

  /// No longer incremented (there is no more Discover video call to log);
  /// kept only so callers that still read it compile.
  final int callLogNotice;

  /// A Discover call is being checked, waiting in the "Diamonds Ran Out"
  /// dialog, or on screen: no other call may start meanwhile.
  bool get isCallActive =>
      videoCall != null ||
      pendingProfile != null ||
      checkingProfile != null ||
      realCall != null ||
      continuePrompt != null;

  DiscoverVideoCallState _copy({
    ProfileModel? videoCall,
    bool clearVideoCall = false,
    ProfileModel? pendingProfile,
    bool clearPending = false,
    ProfileModel? checkingProfile,
    bool clearChecking = false,
    PartnerVideosResponse? videos,
    bool clearVideos = false,
    Duration? videoDuration,
    int? accessNotice,
    int? busyNotice,
    int? callLogNotice,
    int? discoverRefreshNotice,
    bool? isFreeCall,
    ProfileModel? realCall,
    bool clearRealCall = false,
    ProfileModel? continuePrompt,
    bool clearContinuePrompt = false,
    int? continueNotice,
    int? cancelRealCallNotice,
    bool? hasEnoughDiamonds,
  }) => DiscoverVideoCallState(
    videoCall: clearVideoCall ? null : videoCall ?? this.videoCall,
    pendingProfile: clearPending ? null : pendingProfile ?? this.pendingProfile,
    checkingProfile: clearChecking
        ? null
        : checkingProfile ?? this.checkingProfile,
    videos: clearVideos ? null : videos ?? this.videos,
    videoDuration: videoDuration ?? this.videoDuration,
    accessNotice: accessNotice ?? this.accessNotice,
    busyNotice: busyNotice ?? this.busyNotice,
    callLogNotice: callLogNotice ?? this.callLogNotice,
    discoverRefreshNotice: discoverRefreshNotice ?? this.discoverRefreshNotice,
    isFreeCall: isFreeCall ?? this.isFreeCall,
    realCall: clearRealCall ? null : realCall ?? this.realCall,
    continuePrompt: clearContinuePrompt
        ? null
        : continuePrompt ?? this.continuePrompt,
    continueNotice: continueNotice ?? this.continueNotice,
    cancelRealCallNotice: cancelRealCallNotice ?? this.cancelRealCallNotice,
    hasEnoughDiamonds: hasEnoughDiamonds ?? this.hasEnoughDiamonds,
  );

  @override
  List<Object?> get props => [
    videoCall,
    pendingProfile,
    checkingProfile,
    videos,
    videoDuration,
    accessNotice,
    busyNotice,
    callLogNotice,
    discoverRefreshNotice,
    isFreeCall,
    realCall,
    continuePrompt,
    continueNotice,
    cancelRealCallNotice,
    hasEnoughDiamonds,
  ];
}
