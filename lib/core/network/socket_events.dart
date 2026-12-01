/// Socket.IO event names from the Partner App chat socket guide.
///
/// The server has no typing, read-receipt or presence events, and rooms are
/// joined automatically on connect, so only these two exist.
class SocketEvents {
  SocketEvents._();

  /// Client → server: `{conversationId, text}`; ack `{message}` or `{error}`.
  static const String messageSend = 'message:send';

  /// Server → client: `{conversationId, message}`, for messages from either
  /// side, call logs and gift entries.
  static const String messageNew = 'message:new';
}
