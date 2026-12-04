import '../../core/network/api_exception.dart';
import '../../core/network/socket_service.dart';
import '../../core/storage/session_storage.dart';
import '../../core/utils/agora_debug_log.dart';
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
      .map((data) {
        final call = IncomingCall.tryParse(data);
        if (call == null) {
          logAgoraPartner(
            'call:incoming payload could not be parsed (missing callId) — '
            'the incoming-call screen will NOT open for this payload',
          );
        } else {
          logAgoraPartner(
            'call:incoming parsed OK — callId=${call.callId} '
            'channel=${call.channel} callerId=${call.callerId} '
            'callerName=${call.callerName}',
          );
        }
        return call;
      })
      .where((c) => c != null)
      .cast<IncomingCall>();

  /// Call ids whose ring timed out (`call:missed`).
  Stream<String> get missedCalls => _realtime.missed
      .map((data) {
        final id = Json.id(Json.map(data)['callId']);
        logAgoraPartner(
          id.isEmpty
              ? 'call:missed payload had no callId'
              : 'call:missed parsed OK — callId=$id',
        );
        return id;
      })
      .where((id) => id.isNotEmpty);

  Stream<EndedCall> get endedCalls => _realtime.ended
      .map((data) {
        final ended = EndedCall.tryParse(data);
        if (ended == null) {
          logAgoraPartner('call:ended payload could not be parsed');
        } else {
          logAgoraPartner(
            'call:ended parsed OK — callId=${ended.callId} '
            'durationSeconds=${ended.durationSeconds} reason=${ended.reason}',
          );
        }
        return ended;
      })
      .where((c) => c != null)
      .cast<EndedCall>();

  /// The Agora uid for this partner: the last 8 hex digits of their id,
  /// the same formula as the server's `uidFromId()`, so both sides agree.
  int? get localUid {
    final id = Json.id(
      _storage.partnerJson?['_id'] ?? _storage.partnerJson?['id'],
    );
    final uid = uidFromId(id);
    logAgoraPartner(
      uid == null
          ? 'partner id validation FAILED — stored partnerId="$id" is too '
                'short or missing to derive an Agora uid'
          : 'partner id validation OK — partnerId=$id -> uid=$uid',
    );
    return uid;
  }

  static int? uidFromId(String id) {
    if (id.length < 8) return null;
    return int.tryParse(id.substring(id.length - 8), radix: 16);
  }

  /// Accepts the call and returns the channel and token to join with.
  Future<CallJoinInfo> accept(String callId) async {
    logAgoraPartner('accept(): requesting channel/token for callId=$callId');
    final ack = _checked(await _realtime.respond(callId, accept: true));
    final channel = Json.string(ack['channel']) ?? '';
    final token = Json.string(ack['token']) ?? '';
    logAgoraPartner(
      'accept(): channel="${channel.isEmpty ? 'MISSING' : channel}" '
      'token=${token.isEmpty ? 'MISSING' : '${token.length} chars received'}',
    );
    if (channel.isEmpty || token.isEmpty) {
      logAgoraPartner(
        'accept(): FAILING — server ack did not include a usable '
        'channel/token, so the Agora join will not be attempted',
      );
      throw const ApiException(callJoinFailedMessage);
    }
    return CallJoinInfo(channel: channel, token: token);
  }

  Future<void> decline(String callId) async {
    logAgoraPartner('decline(): callId=$callId');
    _checked(await _realtime.respond(callId, accept: false));
  }

  /// Hangs up. The server then sends `call:ended` to both sides.
  Future<void> end(String callId) async {
    logAgoraPartner('end(): callId=$callId');
    _checked(await _realtime.end(callId));
  }

  static const String callJoinFailedMessage =
      'Could not join the call. Please try again.';

  /// Throws the server's `{error}` as an [ApiException].
  static Map<String, dynamic> _checked(Object? response) {
    final ack = Json.map(response);
    final error = Json.string(ack['error']);
    if (error != null && error.isNotEmpty) {
      logAgoraPartner('server returned an error ack: "$error"');
      throw ApiException(error, type: ApiErrorType.badRequest);
    }
    return ack;
  }
}
