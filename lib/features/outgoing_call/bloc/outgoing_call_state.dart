part of 'outgoing_call_bloc.dart';

enum OutgoingCallPhase {
  /// Not started yet.
  idle,

  /// `call:start` is in flight.
  starting,

  /// Waiting for the user to answer.
  ringing,

  /// Accepted; joining the Agora channel.
  connecting,

  /// In the channel during an active call.
  active,

  /// Finished: declined, missed, failed, hung up or timed out. [notice]
  /// has why; the screen shows it and closes.
  ended,
}

class OutgoingCallState extends Equatable {
  const OutgoingCallState({
    required this.user,
    this.phase = OutgoingCallPhase.idle,
    this.callId,
    this.channel,
    this.token,
    this.isEnding = false,
    this.remoteUid,
    this.elapsedSeconds = 0,
    this.earnedPaise = 0,
    this.isMuted = false,
    this.isCameraOn = true,
    this.isRemoteCameraOn = true,
    this.isRemoteMicOn = true,
    this.isSpeakerOn = true,
    this.isReconnecting = false,
    this.emojis = const [],
    this.lastEmojiReaction,
    this.emojiSeq = 0,
    this.notice,
    this.noticeIsError = false,
    this.noticeId = 0,
    this.unanswered = false,
  });

  /// The call ended because the user didn't pick up (timeout, decline or
  /// missed) — the screen closes and the caller sees a "User is Busy" dialog.
  final bool unanswered;

  /// The user being called.
  final PartnerUser user;
  final OutgoingCallPhase phase;
  final String? callId;

  /// Agora channel, from the `call:start` ack or the accept payload.
  final String? channel;

  /// This partner's Agora token, from the `call:start` ack.
  final String? token;

  /// Cancel/End is waiting for the server.
  final bool isEnding;

  /// The user's Agora uid once their video arrives.
  final int? remoteUid;

  /// Talk time, counted from when the user joined.
  final int elapsedSeconds;

  /// Live earnings accumulated during this call, in paise.
  final int earnedPaise;
  final bool isMuted;
  final bool isCameraOn;
  final bool isRemoteCameraOn;
  final bool isRemoteMicOn;
  final bool isSpeakerOn;
  final bool isReconnecting;

  /// Active free emoji options loaded from `/partners/calls/emojis`.
  final List<CallEmojiItem> emojis;
  final CallEmojiReaction? lastEmojiReaction;
  final int emojiSeq;

  /// One-off message (ended, declined, missed, errors), keyed by [noticeId];
  /// the screen shows it once and then closes.
  final String? notice;
  final bool noticeIsError;
  final int noticeId;

  bool get isInCall =>
      phase == OutgoingCallPhase.connecting ||
      phase == OutgoingCallPhase.active;

  static const Object _keep = Object();

  OutgoingCallState copyWith({
    OutgoingCallPhase? phase,
    Object? callId = _keep,
    Object? channel = _keep,
    Object? token = _keep,
    bool? isEnding,
    Object? remoteUid = _keep,
    int? elapsedSeconds,
    int? earnedPaise,
    bool? isMuted,
    bool? isCameraOn,
    bool? isRemoteCameraOn,
    bool? isRemoteMicOn,
    bool? isSpeakerOn,
    bool? isReconnecting,
    List<CallEmojiItem>? emojis,
    CallEmojiReaction? lastEmojiReaction,
    int? emojiSeq,
  }) => OutgoingCallState(
    user: user,
    phase: phase ?? this.phase,
    callId: identical(callId, _keep) ? this.callId : callId as String?,
    channel: identical(channel, _keep) ? this.channel : channel as String?,
    token: identical(token, _keep) ? this.token : token as String?,
    isEnding: isEnding ?? this.isEnding,
    remoteUid: identical(remoteUid, _keep) ? this.remoteUid : remoteUid as int?,
    elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
    earnedPaise: earnedPaise ?? this.earnedPaise,
    isMuted: isMuted ?? this.isMuted,
    isCameraOn: isCameraOn ?? this.isCameraOn,
    isRemoteCameraOn: isRemoteCameraOn ?? this.isRemoteCameraOn,
    isRemoteMicOn: isRemoteMicOn ?? this.isRemoteMicOn,
    isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
    isReconnecting: isReconnecting ?? this.isReconnecting,
    emojis: emojis ?? this.emojis,
    lastEmojiReaction: lastEmojiReaction ?? this.lastEmojiReaction,
    emojiSeq: emojiSeq ?? this.emojiSeq,
    notice: notice,
    noticeIsError: noticeIsError,
    noticeId: noticeId,
    unanswered: unanswered,
  );

  /// This state with a new one-off [message].
  OutgoingCallState withNotice(
    String message, {
    bool isError = false,
    bool unanswered = false,
  }) => OutgoingCallState(
    unanswered: unanswered,
    user: user,
    phase: phase,
    callId: callId,
    channel: channel,
    token: token,
    isEnding: isEnding,
    remoteUid: remoteUid,
    elapsedSeconds: elapsedSeconds,
    earnedPaise: earnedPaise,
    isMuted: isMuted,
    isCameraOn: isCameraOn,
    isRemoteCameraOn: isRemoteCameraOn,
    isRemoteMicOn: isRemoteMicOn,
    isSpeakerOn: isSpeakerOn,
    isReconnecting: isReconnecting,
    emojis: emojis,
    lastEmojiReaction: lastEmojiReaction,
    emojiSeq: emojiSeq,
    notice: message,
    noticeIsError: isError,
    noticeId: noticeId + 1,
  );

  @override
  List<Object?> get props => [
    user,
    phase,
    callId,
    channel,
    token,
    isEnding,
    remoteUid,
    elapsedSeconds,
    earnedPaise,
    isMuted,
    isCameraOn,
    isRemoteCameraOn,
    isRemoteMicOn,
    isSpeakerOn,
    isReconnecting,
    emojis,
    lastEmojiReaction,
    emojiSeq,
    notice,
    noticeIsError,
    noticeId,
    unanswered,
  ];
}
