import '../../core/network/socket_events.dart';
import '../../core/network/socket_service.dart';

/// Video call events on the shared realtime connection (the same socket as
/// chat). Returns raw payloads; the repository parses them.
class CallSocketService {
  const CallSocketService(this._socket);

  final SocketService _socket;

  Stream<dynamic> get incoming => _socket.on(SocketEvents.callIncoming);
  Stream<dynamic> get missed => _socket.on(SocketEvents.callMissed);
  Stream<dynamic> get ended => _socket.on(SocketEvents.callEnded);

  /// `call:respond`; ack `{call, channel, token}` / `{call}` / `{error}`.
  Future<dynamic> respond(String callId, {required bool accept}) =>
      _socket.emitWithAck(SocketEvents.callRespond, {
        'callId': callId,
        'accept': accept,
      });

  /// `call:end`; ack `{call, diamondBalance?}` or `{error}`.
  Future<dynamic> end(String callId) =>
      _socket.emitWithAck(SocketEvents.callEnd, {'callId': callId});
}
