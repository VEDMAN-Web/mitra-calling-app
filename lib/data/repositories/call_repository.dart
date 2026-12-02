import '../../core/network/api_exception.dart';
import '../../core/network/socket_service.dart';
import '../../core/storage/session_storage.dart';
import '../../core/utils/json_parsing.dart';
import '../models/call_models.dart';
import '../services/call_socket_service.dart';

/// Incoming video calls for the partner. The partner only answers calls;
/// it never starts one.
class CallRepository {
  CallRepository({required this._realtime, required this._storage});

  factory CallRepository.fromSocket(
    SocketService socket,
    SessionStorage storage,
  ) => CallRepository(realtime: CallSocketService(socket), storage: storage);

  final CallSocketService _realtime;
  final SessionStorage _storage;

  Stream<IncomingCall> get incomingCalls => _realtime.incoming
      .map(IncomingCall.tryParse)
      .where((c) => c != null)
      .cast<IncomingCall>();

  /// Call ids whose ring timed out (`call:missed`).
  Stream<String> get missedCalls => _realtime.missed
      .map((data) => Json.id(Json.map(data)['callId']))
      .where((id) => id.isNotEmpty);

  Stream<EndedCall> get endedCalls => _realtime.ended
      .map(EndedCall.tryParse)
      .where((c) => c != null)
      .cast<EndedCall>();

  /// The Agora uid for this partner: the last 8 hex digits of their id,
  /// the same formula as the server's `uidFromId()`, so both sides agree.
  int? get localUid {
    final id = Json.id(
      _storage.partnerJson?['_id'] ?? _storage.partnerJson?['id'],
    );
    return uidFromId(id);
  }

  static int? uidFromId(String id) {
    if (id.length < 8) return null;
    return int.tryParse(id.substring(id.length - 8), radix: 16);
  }

  /// Accepts the call and returns the channel and token to join with.
  Future<CallJoinInfo> accept(String callId) async {
    final ack = _checked(await _realtime.respond(callId, accept: true));
    final channel = Json.string(ack['channel']) ?? '';
    final token = Json.string(ack['token']) ?? '';
    if (channel.isEmpty || token.isEmpty) {
      throw const ApiException(callJoinFailedMessage);
    }
    return CallJoinInfo(channel: channel, token: token);
  }

  Future<void> decline(String callId) async =>
      _checked(await _realtime.respond(callId, accept: false));

  /// Hangs up. The server then sends `call:ended` to both sides.
  Future<void> end(String callId) async =>
      _checked(await _realtime.end(callId));

  static const String callJoinFailedMessage =
      'Could not join the call. Please try again.';

  /// Throws the server's `{error}` as an [ApiException].
  static Map<String, dynamic> _checked(Object? response) {
    final ack = Json.map(response);
    final error = Json.string(ack['error']);
    if (error != null && error.isNotEmpty) {
      throw ApiException(error, type: ApiErrorType.badRequest);
    }
    return ack;
  }
}
