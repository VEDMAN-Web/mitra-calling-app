part of 'call_bloc.dart';

enum CallPhase {
  /// No call.
  idle,

  /// A user is calling; the incoming-call screen is up.
  ringing,

  /// Accepted; joining the Agora channel.
  connecting,

  /// In the channel (the caller may still be joining: see [CallState.remoteUid]).
  active,
}

class CallState extends Equatable {
  const CallState({
    this.phase = CallPhase.idle,
    this.call,
    this.channel,
    this.isResponding = false,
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
  });

  final CallPhase phase;
  final IncomingCall? call;

  /// Agora channel joined, from the accept ack.
  final String? channel;

  /// Accept or decline is waiting for the server.
  final bool isResponding;

  /// The caller's Agora uid once their video arrives.
  final int? remoteUid;

  /// Talk time, counted from when the caller joined.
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

  /// One-off message for the partner (call ended, missed, errors), keyed by
  /// [noticeId].
  final String? notice;
  final bool noticeIsError;
  final int noticeId;

  bool get isInCall =>
      phase == CallPhase.connecting || phase == CallPhase.active;

  static const Object _keep = Object();

  CallState copyWith({
    CallPhase? phase,
    Object? call = _keep,
    Object? channel = _keep,
    bool? isResponding,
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
  }) => CallState(
    phase: phase ?? this.phase,
    call: identical(call, _keep) ? this.call : call as IncomingCall?,
    channel: identical(channel, _keep) ? this.channel : channel as String?,
    isResponding: isResponding ?? this.isResponding,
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
  );

  /// This state with a new one-off [message].
  CallState withNotice(String message, {bool isError = false}) => CallState(
    phase: phase,
    call: call,
    channel: channel,
    isResponding: isResponding,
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

  /// Back to no call, keeping the notice counter.
  CallState cleared() => CallState(
    notice: notice,
    noticeIsError: noticeIsError,
    noticeId: noticeId,
  );

  @override
  List<Object?> get props => [
    phase,
    call,
    channel,
    isResponding,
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
  ];
}
