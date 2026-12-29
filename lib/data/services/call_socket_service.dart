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

  /// The called user accepted a call this partner started.
  Stream<dynamic> get accepted => _socket.on(SocketEvents.callAccepted).map((
    data,
  ) {
    logAgoraPartner('socket event "${SocketEvents.callAccepted}" raw=$data');
    return data;
  });

  /// The called user declined a call this partner started.
  Stream<dynamic> get declined => _socket.on(SocketEvents.callDeclined).map((
    data,
  ) {
    logAgoraPartner('socket event "${SocketEvents.callDeclined}" raw=$data');
    return data;
  });

  /// Server → client: `{callId, amountDiamonds, amountInr, chunkSeconds}`.
  Stream<dynamic> get earningCredited =>
      _socket.on(SocketEvents.callEarningCredited).map((data) {
        logAgoraPartner(
          'socket event "${SocketEvents.callEarningCredited}" raw=$data',
        );
        return data;
      });

  /// Server → client: `{callId, emojiId, emoji, label, senderRole, senderId, sentAt}`.
  Stream<dynamic> get emojiReceived => _socket.on(SocketEvents.callEmoji).map((
    data,
  ) {
    logAgoraPartner('socket event "${SocketEvents.callEmoji}" raw=$data');
    return data;
  });

  /// Server → client: `{callId, senderRole, senderId, isCameraOn?, isMicOn?, sentAt}`.
  Stream<dynamic> get mediaStateReceived =>
      _socket.on(SocketEvents.callMediaState).map((data) {
        logAgoraPartner(
          'socket event "${SocketEvents.callMediaState}" raw=$data',
        );
        return data;
      });

  /// `call:start`; ack `{call, channel, token}` or `{error}`.
  Future<dynamic> start(String userId) async {
    logAgoraPartner(
      'emit "${SocketEvents.callStart}" userId=$userId '
      '(socket connected=${_socket.isConnected})',
    );
    final ack = await _socket.emitWithAck(SocketEvents.callStart, {
      'userId': userId,
    });
    logAgoraPartner('ack "${SocketEvents.callStart}" userId=$userId: $ack');
    return ack;
  }

  /// `call:joined`; ack `{ok: true}` or `{error}`.
  Future<dynamic> joined(String callId, {int? intervalSeconds}) async {
    logAgoraPartner(
      'emit "${SocketEvents.callJoined}" callId=$callId '
      '(socket connected=${_socket.isConnected})',
    );
    final ack = await _socket.emitWithAck(SocketEvents.callJoined, {
      'callId': callId,
      'intervalSeconds': ?intervalSeconds,
    });
    logAgoraPartner('ack "${SocketEvents.callJoined}" callId=$callId: $ack');
    return ack;
  }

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

  /// `call:emoji`; ack `{ok: true, reaction}` or `{error}`.
  Future<dynamic> sendEmoji(
    String callId, {
    String? emojiId,
    required String emoji,
  }) async {
    logAgoraPartner(
      'emit "${SocketEvents.callEmoji}" callId=$callId emoji=$emoji '
      '(socket connected=${_socket.isConnected})',
    );
    final ack = await _socket.emitWithAck(SocketEvents.callEmoji, {
      'callId': callId,
      if (emojiId != null && emojiId.isNotEmpty) 'emojiId': emojiId,
      'emoji': emoji,
    });
    logAgoraPartner('ack "${SocketEvents.callEmoji}" callId=$callId: $ack');
    return ack;
  }

  /// `call:media_state`; ack `{ok: true, state}` or `{error}`.
  Future<dynamic> sendMediaState(
    String callId, {
    bool? isCameraOn,
    bool? isMicOn,
  }) async {
    logAgoraPartner(
      'emit "${SocketEvents.callMediaState}" callId=$callId '
      'isCameraOn=$isCameraOn isMicOn=$isMicOn '
      '(socket connected=${_socket.isConnected})',
    );
    final ack = await _socket.emitWithAck(SocketEvents.callMediaState, {
      'callId': callId,
      'isCameraOn': ?isCameraOn,
      'isMicOn': ?isMicOn,
    });
    logAgoraPartner(
      'ack "${SocketEvents.callMediaState}" callId=$callId: $ack',
    );
    return ack;
  }
}
