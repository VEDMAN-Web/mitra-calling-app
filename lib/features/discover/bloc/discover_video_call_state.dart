part of 'discover_video_call_bloc.dart';

class DiscoverVideoCallState extends Equatable {
  const DiscoverVideoCallState({
    this.videoCall,
    this.videoCallToken,
    this.isAutomaticRecordedCall = false,
    this.pendingProfile,
    this.checkingProfile,
    this.videoDuration = const Duration(seconds: 30),
    this.accessNotice = 0,
    this.connectionErrorNotice = 0,
    this.connectionErrorMessage,
    this.callLogNotice = 0,
    this.isFreeCall = false,
    this.realCall,
    this.continuePrompt,
    this.continueNotice = 0,
    this.cancelRealCallNotice = 0,
    this.cancelRealCallUpgraded = false,
    this.hasEnoughDiamonds = false,
    this.requiredDiamonds,
    this.busyPrompt,
    this.busyNotice = 0,
    this.archiveProfile,
    this.archiveNotice = 0,
  });

  /// True when this call is the newly registered user's first free 30s call.
  final bool isFreeCall;

  /// The partner of a real (Agora) call: the call runs in [RealCallBloc]
  /// (which emits `call:start` and handles Cases 1–5). Null when none.
  final ProfileModel? realCall;

  /// The partner whose fallback video call (the publisher's stream) is on
  /// screen; null when none.
  final ProfileModel? videoCall;

  /// Token returned by `POST /api/calls/agora-token` for [videoCall],
  /// carrying `{callId, channel, token, uid, publisherUid, allVideosWatched,
  /// intervalSeconds}`.
  final CallToken? videoCallToken;

  /// True only when [videoCall] was started by accepting an automatic incoming
  /// recorded-video call (applies the strict 59-second duration limit).
  final bool isAutomaticRecordedCall;

  /// No longer set (the free-call / diamonds dialog before a video call no
  /// longer exists); kept only so callers that still read it compile.
  final ProfileModel? pendingProfile;

  /// The partner a tap or a real-call outcome is being resolved for, so
  /// nothing else may start meanwhile.
  final ProfileModel? checkingProfile;

  /// No longer meaningful (paired with [videoCall], which is no longer
  /// set); kept only so callers that still read it compile.
  final Duration videoDuration;

  /// Incremented when `check-eligibility` returns `hasEnoughDiamonds: false`:
  /// opens the diamonds / buy-diamonds dialog before starting a call.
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
  final int? requiredDiamonds;

  /// New each time `check-eligibility` or a fallback video call could not
  /// connect.
  final int connectionErrorNotice;

  /// Optional server error message to display for [connectionErrorNotice]
  /// (e.g. HTTP 403/409).
  final String? connectionErrorMessage;

  /// New each time a real (Agora) call that went unanswered must be ended
  /// quietly (the fallback video call or Busy dialog takes its place).
  final int cancelRealCallNotice;

  /// True when `POST /api/calls/agora-token` succeeded and upgraded the same
  /// `callId` into a live Direct Video call (skip emitting `call:end`).
  final bool cancelRealCallUpgraded;

  /// No longer incremented (there is no more Discover video call to log);
  /// kept only so callers that still read it compile.
  final int callLogNotice;

  /// Partner for whom `POST /api/calls/agora-token` returned 404
  /// `"No unwatched videos remaining"`.
  final ProfileModel? busyPrompt;

  /// Incremented when [busyPrompt] should show the "Partner is Busy" dialog.
  final int busyNotice;

  /// Partner profile to move to Archive (after `allVideosWatched == true`
  /// call ends, or on 404 `"No unwatched videos remaining"`).
  final ProfileModel? archiveProfile;

  /// Incremented when [archiveProfile] should be archived & Discover
  /// refreshed.
  final int archiveNotice;

  /// A Discover call is being checked, waiting in a prompt, or on screen:
  /// no other call may start meanwhile.
  bool get isCallActive =>
      videoCall != null ||
      pendingProfile != null ||
      checkingProfile != null ||
      realCall != null ||
      continuePrompt != null;

  DiscoverVideoCallState _copy({
    ProfileModel? videoCall,
    bool clearVideoCall = false,
    CallToken? videoCallToken,
    bool? isAutomaticRecordedCall,
    ProfileModel? pendingProfile,
    bool clearPending = false,
    ProfileModel? checkingProfile,
    bool clearChecking = false,
    Duration? videoDuration,
    int? accessNotice,
    int? connectionErrorNotice,
    String? connectionErrorMessage,
    bool clearConnectionErrorMessage = false,
    int? callLogNotice,
    bool? isFreeCall,
    ProfileModel? realCall,
    bool clearRealCall = false,
    ProfileModel? continuePrompt,
    bool clearContinuePrompt = false,
    int? continueNotice,
    int? cancelRealCallNotice,
    bool? cancelRealCallUpgraded,
    bool? hasEnoughDiamonds,
    int? requiredDiamonds,
    bool clearRequiredDiamonds = false,
    ProfileModel? busyPrompt,
    int? busyNotice,
    ProfileModel? archiveProfile,
    int? archiveNotice,
  }) => DiscoverVideoCallState(
    videoCall: clearVideoCall ? null : videoCall ?? this.videoCall,
    videoCallToken: clearVideoCall
        ? null
        : videoCallToken ?? this.videoCallToken,
    isAutomaticRecordedCall: clearVideoCall
        ? false
        : isAutomaticRecordedCall ?? this.isAutomaticRecordedCall,
    pendingProfile: clearPending ? null : pendingProfile ?? this.pendingProfile,
    checkingProfile: clearChecking
        ? null
        : checkingProfile ?? this.checkingProfile,
    videoDuration: videoDuration ?? this.videoDuration,
    accessNotice: accessNotice ?? this.accessNotice,
    connectionErrorNotice: connectionErrorNotice ?? this.connectionErrorNotice,
    connectionErrorMessage: clearConnectionErrorMessage
        ? null
        : connectionErrorMessage ?? this.connectionErrorMessage,
    callLogNotice: callLogNotice ?? this.callLogNotice,
    isFreeCall: isFreeCall ?? this.isFreeCall,
    realCall: clearRealCall ? null : realCall ?? this.realCall,
    continuePrompt: clearContinuePrompt
        ? null
        : continuePrompt ?? this.continuePrompt,
    continueNotice: continueNotice ?? this.continueNotice,
    cancelRealCallNotice: cancelRealCallNotice ?? this.cancelRealCallNotice,
    cancelRealCallUpgraded:
        cancelRealCallUpgraded ?? this.cancelRealCallUpgraded,
    hasEnoughDiamonds: hasEnoughDiamonds ?? this.hasEnoughDiamonds,
    requiredDiamonds: clearRequiredDiamonds
        ? null
        : requiredDiamonds ?? this.requiredDiamonds,
    busyPrompt: busyPrompt ?? this.busyPrompt,
    busyNotice: busyNotice ?? this.busyNotice,
    archiveProfile: archiveProfile ?? this.archiveProfile,
    archiveNotice: archiveNotice ?? this.archiveNotice,
  );

  @override
  List<Object?> get props => [
    videoCall,
    videoCallToken,
    isAutomaticRecordedCall,
    pendingProfile,
    checkingProfile,
    videoDuration,
    accessNotice,
    connectionErrorNotice,
    connectionErrorMessage,
    callLogNotice,
    isFreeCall,
    realCall,
    continuePrompt,
    continueNotice,
    cancelRealCallNotice,
    cancelRealCallUpgraded,
    hasEnoughDiamonds,
    requiredDiamonds,
    busyPrompt,
    busyNotice,
    archiveProfile,
    archiveNotice,
  ];
}
