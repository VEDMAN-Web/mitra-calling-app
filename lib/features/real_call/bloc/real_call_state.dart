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
    this.isCameraOff = false,
    this.isPartnerCameraOn = true,
    this.isPartnerMicOn = true,
    this.endNotice = 0,
    this.endMessage,
    this.noAnswerNotice = 0,
    this.offlineDialogNotice = 0,
    this.busyDialogNotice = 0,
    this.lastDialogProfile,
    this.lastCallWasActive = false,
    this.diamondBalance,
    this.isFreeCall = false,
    this.freeCallSeconds = 0,
    this.freeTrialStartedNotice = 0,
    this.lastEndReason,
    this.lastEndWasFreeTrial = false,
    this.continueCallNotice = 0,
    this.suppressPostCallContinue = false,
    this.showTimer = true,
    this.lowDiamondNotice = 0,
    this.lowDiamondBalance = 20,
    this.lowDiamondRequired = 20,
    this.lowDiamondMessage,
    this.emojiNotice = 0,
    this.lastEmoji,
    this.lastEmojiFromPartner = false,
    this.incomingCallFinishedNotice = 0,
    this.lastIncomingProfile,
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
  final bool isCameraOff;
  final bool isPartnerCameraOn;
  final bool isPartnerMicOn;

  /// New each time a call ended; [endMessage] says how (declined, no
  /// answer, ended, an error...).
  final int endNotice;
  final String? endMessage;

  /// New each time a call goes unanswered (`call:missed`, or Case 5 busy wait):
  /// the connecting screen stays up while `POST /api/calls/agora-token` is fetched.
  final int noAnswerNotice;

  /// New each time Case 1 ("Partner is offline") occurs.
  final int offlineDialogNotice;

  /// New each time Case 2 (`call:declined` -> "Partner is Busy") occurs.
  final int busyDialogNotice;

  /// Partner associated with [offlineDialogNotice] or [busyDialogNotice].
  final ProfileModel? lastDialogProfile;

  /// Whether the just-finished call reached [RealCallStatus.active].
  final bool lastCallWasActive;

  /// The balance from the latest `call:diamonds_deducted` this call (null
  /// until the first minute is billed). Reset to null once the call ends.
  final int? diamondBalance;

  /// True when this call is the newly registered user's first free 30s call.
  final bool isFreeCall;

  /// Remaining/configured free trial duration in seconds (30 or 0).
  final int freeCallSeconds;

  /// Bumped when `call:free_trial_started` arrives on Socket.IO.
  final int freeTrialStartedNotice;

  /// Optional `reason` from the latest server `call:ended` event.
  final String? lastEndReason;

  /// True when the just-finished call was a 30s free trial call.
  final bool lastEndWasFreeTrial;

  /// Incremented each time a normal call reaches [RealCallBloc.realCallDuration]
  /// (59 s) and should ask the user whether to continue or end.
  final int continueCallNotice;

  /// Set when a call ends directly from the in-call 59 s Continue Call
  /// prompt so Home does not show a duplicate post-call prompt immediately.
  final bool suppressPostCallContinue;

  /// Whether the call duration timer should be visible on [RealCallScreen].
  /// Hidden when `diamondBalance > 100` (`false`), shown when `<= 100` (`true`).
  final bool showTimer;

  /// Incremented once when the remaining balance drops to `<= 20` during a
  /// real 2-way call (`call:low_diamonds` or `isLowDiamonds == true`).
  final int lowDiamondNotice;

  /// Remaining diamond balance reported by the low-diamond warning event.
  final int lowDiamondBalance;

  /// Per-minute required diamonds reported by `call:low_diamonds`.
  final int lowDiamondRequired;

  /// Optional server message sent with `call:low_diamonds`.
  final String? lowDiamondMessage;

  /// Bumped each time a floating emoji reaction should animate on screen.
  final int emojiNotice;

  /// Latest floating emoji to animate when [emojiNotice] changes.
  final String? lastEmoji;

  /// True when [lastEmoji] arrived from the partner over `call:emoji`.
  final bool lastEmojiFromPartner;

  /// Bumped whenever an incoming real call finishes (declined, missed/timeout,
  /// or accepted and later ended), so Home can open that partner's chat.
  final int incomingCallFinishedNotice;

  /// Partner of the incoming real call that just finished.
  final ProfileModel? lastIncomingProfile;

  bool get isCallActive => status != RealCallStatus.idle;

  RealCallState copyWith({
    RealCallStatus? status,
    ProfileModel? profile,
    int? remoteUid,
    bool clearRemote = false,
    int? publisherUid,
    int? seconds,
    bool? isMuted,
    bool? isCameraOff,
    bool? isPartnerCameraOn,
    bool? isPartnerMicOn,
    int? noAnswerNotice,
    int? diamondBalance,
    bool? isFreeCall,
    int? freeCallSeconds,
    int? freeTrialStartedNotice,
    int? continueCallNotice,
    bool? suppressPostCallContinue,
    bool? showTimer,
    int? lowDiamondNotice,
    int? lowDiamondBalance,
    int? lowDiamondRequired,
    String? lowDiamondMessage,
    int? emojiNotice,
    String? lastEmoji,
    bool? lastEmojiFromPartner,
    int? incomingCallFinishedNotice,
    ProfileModel? lastIncomingProfile,
  }) => RealCallState(
    status: status ?? this.status,
    profile: profile ?? this.profile,
    remoteUid: clearRemote ? null : remoteUid ?? this.remoteUid,
    publisherUid: publisherUid ?? this.publisherUid,
    seconds: seconds ?? this.seconds,
    isMuted: isMuted ?? this.isMuted,
    isCameraOff: isCameraOff ?? this.isCameraOff,
    isPartnerCameraOn: isPartnerCameraOn ?? this.isPartnerCameraOn,
    isPartnerMicOn: isPartnerMicOn ?? this.isPartnerMicOn,
    endNotice: endNotice,
    endMessage: endMessage,
    noAnswerNotice: noAnswerNotice ?? this.noAnswerNotice,
    offlineDialogNotice: offlineDialogNotice,
    busyDialogNotice: busyDialogNotice,
    lastDialogProfile: lastDialogProfile,
    lastCallWasActive: lastCallWasActive,
    diamondBalance: diamondBalance ?? this.diamondBalance,
    isFreeCall: isFreeCall ?? this.isFreeCall,
    freeCallSeconds: freeCallSeconds ?? this.freeCallSeconds,
    freeTrialStartedNotice:
        freeTrialStartedNotice ?? this.freeTrialStartedNotice,
    lastEndReason: lastEndReason,
    lastEndWasFreeTrial: lastEndWasFreeTrial,
    continueCallNotice: continueCallNotice ?? this.continueCallNotice,
    suppressPostCallContinue:
        suppressPostCallContinue ?? this.suppressPostCallContinue,
    showTimer: showTimer ?? this.showTimer,
    lowDiamondNotice: lowDiamondNotice ?? this.lowDiamondNotice,
    lowDiamondBalance: lowDiamondBalance ?? this.lowDiamondBalance,
    lowDiamondRequired: lowDiamondRequired ?? this.lowDiamondRequired,
    lowDiamondMessage: lowDiamondMessage ?? this.lowDiamondMessage,
    emojiNotice: emojiNotice ?? this.emojiNotice,
    lastEmoji: lastEmoji ?? this.lastEmoji,
    lastEmojiFromPartner: lastEmojiFromPartner ?? this.lastEmojiFromPartner,
    incomingCallFinishedNotice:
        incomingCallFinishedNotice ?? this.incomingCallFinishedNotice,
    lastIncomingProfile: lastIncomingProfile ?? this.lastIncomingProfile,
  );

  @override
  List<Object?> get props => [
    status,
    profile,
    remoteUid,
    publisherUid,
    seconds,
    isMuted,
    isCameraOff,
    isPartnerCameraOn,
    isPartnerMicOn,
    endNotice,
    endMessage,
    noAnswerNotice,
    offlineDialogNotice,
    busyDialogNotice,
    lastDialogProfile,
    lastCallWasActive,
    diamondBalance,
    isFreeCall,
    freeCallSeconds,
    freeTrialStartedNotice,
    lastEndReason,
    lastEndWasFreeTrial,
    continueCallNotice,
    suppressPostCallContinue,
    showTimer,
    lowDiamondNotice,
    lowDiamondBalance,
    lowDiamondRequired,
    lowDiamondMessage,
    emojiNotice,
    lastEmoji,
    lastEmojiFromPartner,
    incomingCallFinishedNotice,
    lastIncomingProfile,
  ];
}
