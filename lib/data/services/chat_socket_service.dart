import '../../core/network/socket_events.dart';
import '../../core/network/socket_service.dart';

/// Chat events on the shared realtime connection. Returns raw payloads; the
/// repository parses them.
class ChatSocketService {
  const ChatSocketService(this._socket);

  final SocketService _socket;

  /// `message:new` payloads: `{conversationId, message}`.
  Stream<dynamic> get newMessages => _socket.on(SocketEvents.messageNew);

  /// Emits `message:send`; completes with the ack `{message}` or `{error}`.
  Future<dynamic> sendMessage(String conversationId, String text) =>
      _socket.emitWithAck(SocketEvents.messageSend, {
        'conversationId': conversationId,
        'text': text,
      });
}
