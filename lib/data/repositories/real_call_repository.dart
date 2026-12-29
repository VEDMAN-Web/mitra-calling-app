import '../../core/network/chat_socket_service.dart';
import '../../core/network/token_manager.dart';

/// Real (Agora) video calls over the app's one socket: `call:start`,
/// `call:end` and the `call:accepted / declined / missed / ended` events.
class RealCallRepository {
  RealCallRepository({
    required ChatSocketService socket,
    required TokenManager tokenManager,
  }) : _socket = socket,
       _tokens = tokenManager;

  final ChatSocketService _socket;
  final TokenManager _tokens;

  Stream<CallSocketEvent> get events => _socket.callEvents;

  /// `call:incoming`: a partner calling this user, on every connection.
  Stream<IncomingCall> get incomingCalls => _socket.incomingCalls;

  /// The logged-in user's id (the Agora uid is derived from it).
  String? get userId => _tokens.userId;

  /// Makes sure the socket is connecting (a call needs it).
  void ensureConnected() => _socket.connect();

  Future<CallStartAck> startCall(String partnerId) =>
      _socket.startCall(partnerId);

  /// `call:respond {callId, accept}`: answers an incoming call.
  Future<CallRespondAck> respondToCall(String callId, bool accept) =>
      _socket.respondToCall(callId, accept);

  /// Returns the updated diamond balance when the server sends it.
  Future<int?> endCall(String callId) => _socket.endCall(callId);

  /// `call:joined {callId, intervalSeconds?}`: tells the server this device's
  /// Agora join succeeded. Safe to call more than once for the same call.
  Future<void> emitJoined(String callId, {int? intervalSeconds}) =>
      _socket.emitJoined(callId, intervalSeconds: intervalSeconds);

  /// `call:decline_continue {callId}`: user closed (`×`) the low-diamond
  /// popup to finish the current minute without continuing.
  Future<void> declineContinue(String callId) =>
      _socket.declineContinue(callId);

  /// `call:emoji {callId, emojiId, emoji}`: sends a free video call emoji
  /// reaction over the shared socket.
  Future<void> sendCallEmoji({
    required String callId,
    required String emojiId,
    required String emoji,
  }) => _socket.sendCallEmoji(callId: callId, emojiId: emojiId, emoji: emoji);

  /// `call:media_state {callId, isCameraOn?, isMicOn?}`: syncs local camera
  /// or mic toggle during a real-to-real video call.
  Future<void> sendMediaState({
    required String callId,
    bool? isCameraOn,
    bool? isMicOn,
  }) => _socket.sendCallMediaState(
    callId: callId,
    isCameraOn: isCameraOn,
    isMicOn: isMicOn,
  );
}
