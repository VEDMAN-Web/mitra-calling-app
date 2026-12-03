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
    this.vipLockedNotice = 0,
    this.continuePrompt,
    this.continueNotice = 0,
    this.cancelRealCallNotice = 0,
    this.hasEnoughDiamonds = false,
  });

  /// [videoCall] is the app's one free first call (no payment dialog
  /// before or after it).

  final bool isFreeCall;

  /// New each time the Discover list should be refreshed (a video-icon tap
  /// found no video).
  final int discoverRefreshNotice;

  /// The partner of a real (Agora) call: the videos API said `real`. The
  /// call itself runs in the real-call bloc; this keeps every other call
  /// (and the call icons) off meanwhile. Null when none.
  final ProfileModel? realCall;

  /// The partner whose video call is on screen; null when none.
  final ProfileModel? videoCall;

  /// The partner tapped after the free video was used, waiting for the
  /// "Diamonds Ran Out" dialog's answer.
  final ProfileModel? pendingProfile;

  /// The partner whose videos are being fetched after a tap.
  final ProfileModel? checkingProfile;

  /// The videos fetched for [videoCall] / [pendingProfile] on this tap.
  final PartnerVideosResponse? videos;

  /// How long [videoCall] lasts before it ends by itself: resolved from
  /// [videos]'s `index` (0 -> 30 s, 1 and 2 -> 60 s) when the API sent one.
  final Duration videoDuration;

  /// New each time the "Diamonds Ran Out" dialog should open.
  final int accessNotice;

  /// New each time a VIP partner was tapped while VIP is locked.
  final int vipLockedNotice;

  /// The partner waiting for the Continue Call dialog's answer, after a
  /// video or real call ended before its last index; null when none.
  final ProfileModel? continuePrompt;

  /// New each time the Continue Call dialog should open for
  /// [continuePrompt].
  final int continueNotice;

  /// The `check-eligibility` API's answer for [continuePrompt], read when
  /// [continueNotice] opens its dialog.
  final bool hasEnoughDiamonds;

  /// New each time "The Host is Busy" dialog should open (no video).
  final int busyNotice;

  /// New each time a real (Agora) call that went unanswered must be ended
  /// quietly (the fallback video, or "The Host is Busy", takes its place:
  /// no "call ended" message, no Continue Call dialog for it).
  final int cancelRealCallNotice;

  /// New each time a call's outcome was saved by the call-log API.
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
    int? vipLockedNotice,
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
    vipLockedNotice: vipLockedNotice ?? this.vipLockedNotice,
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
    vipLockedNotice,
    continuePrompt,
    continueNotice,
    cancelRealCallNotice,
    hasEnoughDiamonds,
  ];
}
