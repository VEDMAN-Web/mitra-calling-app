import '../../core/network/socket_events.dart';
import '../../core/network/socket_service.dart';
import '../../core/utils/agora_debug_log.dart';

/// Video call events on the shared realtime connection (the same socket as
/// chat). Returns raw payloads; the repository parses them.
class CallSocketService {
  const CallSocketService(this._socket);

  final SocketService _socket;

  Stream<dynamic> get incoming => _socket.on(SocketEvents.callIncoming).map((
    data,
  ) {
    logAgoraPartner('socket event "${SocketEvents.callIncoming}" raw=$data');
    return data;
  });

  Stream<dynamic> get missed => _socket.on(SocketEvents.callMissed).map((data) {
    logAgoraPartner('socket event "${SocketEvents.callMissed}" raw=$data');
    return data;
  });

  Stream<dynamic> get ended => _socket.on(SocketEvents.callEnded).map((data) {
    logAgoraPartner('socket event "${SocketEvents.callEnded}" raw=$data');
    return data;
  });

  /// `call:respond`; ack `{call, channel, token}` / `{call}` / `{error}`.
  Future<dynamic> respond(String callId, {required bool accept}) async {
    logAgoraPartner(
      'emit "${SocketEvents.callRespond}" callId=$callId accept=$accept '
      '(socket connected=${_socket.isConnected})',
    );
    final ack = await _socket.emitWithAck(SocketEvents.callRespond, {
      'callId': callId,
      'accept': accept,
    });
    logAgoraPartner('ack "${SocketEvents.callRespond}" callId=$callId: $ack');
    return ack;
  }

  /// `call:end`; ack `{call, diamondBalance?}` or `{error}`.
  Future<dynamic> end(String callId) async {
    logAgoraPartner(
      'emit "${SocketEvents.callEnd}" callId=$callId '
      '(socket connected=${_socket.isConnected})',
    );
    final ack = await _socket.emitWithAck(SocketEvents.callEnd, {
      'callId': callId,
    });
    logAgoraPartner('ack "${SocketEvents.callEnd}" callId=$callId: $ack');
    return ack;
  }
}
