/// Socket.IO event names from the Partner App socket guides (chat and video
/// call). All of them share one connection.
///
/// The server has no typing, read-receipt or presence events, and rooms are
/// joined automatically on connect. The partner never starts a call, so
/// `call:start` is deliberately absent.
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
}
