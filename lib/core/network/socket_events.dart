/// Socket.IO event names from the Partner App socket guides (chat and video
/// call). All of them share one connection.
///
/// The server has no typing, read-receipt or presence events, and rooms are
/// joined automatically on connect. The partner mostly only answers calls;
/// the Users tab is the one place it starts one (`call:start`), mirroring
/// the `{ partnerId }` flow documented for the user app with `{ userId }`.
class SocketEvents {
  SocketEvents._();

  // Chat.

  /// Client → server: `{conversationId, text}`; ack `{message}` or `{error}`.
  static const String messageSend = 'message:send';

  /// Server → client: `{conversationId, message}`, for messages from either
  /// side, call logs and gift entries.
  static const String messageNew = 'message:new';

  // Video calls.

  /// Server → client: `{callId, channel, caller: {id, name, avatarUrl}}`.
  static const String callIncoming = 'call:incoming';

  /// Server → client: `{callId}`, the ring timed out (~30s).
  static const String callMissed = 'call:missed';

  /// Server → client: `{callId, durationSeconds, reason}`.
  static const String callEnded = 'call:ended';

  /// Client → server: `{callId, accept}`; ack `{call, channel, token}` when
  /// accepted, `{call}` when declined, or `{error}`.
  static const String callRespond = 'call:respond';

  /// Client → server: `{callId}`; ack `{call, diamondBalance?}` or `{error}`.
  static const String callEnd = 'call:end';

  /// Client → server, from the Users tab: `{userId}`; ack
  /// `{call, channel, token}` (channel/token are this partner's, to join
  /// once accepted) or `{error}`.
  static const String callStart = 'call:start';

  /// Server → client: `{callId, channel}` — the called user accepted.
  static const String callAccepted = 'call:accepted';

  /// Server → client: `{callId}` — the called user declined.
  static const String callDeclined = 'call:declined';

  /// Client → server, once this device's Agora join succeeds:
  /// `{callId, intervalSeconds?}`; ack `{ok: true}` or `{error}`.
  static const String callJoined = 'call:joined';

  /// Server → client: `{callId, amountDiamonds, amountInr, chunkSeconds}`.
  static const String callEarningCredited = 'call:earning_credited';

  /// Client ↔ server: `{callId, emojiId?, emoji, label?, senderRole?, senderId?}`.
  static const String callEmoji = 'call:emoji';

  /// Client ↔ server: `{callId, isCameraOn?, isMicOn?, senderRole?, senderId?, sentAt?}`.
  static const String callMediaState = 'call:media_state';

  /// Server → client: `{..., bonusInr}`.
  static const String giftReceived = 'gift:received';

  /// Server → client: `{type, title?, message?, data?}`.
  static const String notificationNew = 'notification:new';
}
