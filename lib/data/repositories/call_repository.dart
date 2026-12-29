import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/socket_service.dart';
import '../../core/storage/session_storage.dart';
import '../../core/utils/agora_debug_log.dart';
import '../../core/utils/json_parsing.dart';
import '../models/call_models.dart';
import '../services/call_socket_service.dart';

/// Video calls for the partner: answering calls from users, and — from the
/// Users tab — starting calls to them.
class CallRepository {
  CallRepository({
    required this._realtime,
    required this._storage,
    this._client,
  });

  factory CallRepository.fromSocket(
    SocketService socket,
    SessionStorage storage, {
    ApiClient? client,
  }) => CallRepository(
    realtime: CallSocketService(socket),
    storage: storage,
    client: client,
  );

  final CallSocketService _realtime;
  final SessionStorage _storage;
  final ApiClient? _client;
  List<CallEmojiItem>? _cachedEmojis;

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
        final id = extractCallId(data);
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

  /// The user accepted a call this partner started.
  Stream<CallAccepted> get acceptedCalls => _realtime.accepted
      .map((data) {
        final accepted = CallAccepted.tryParse(data);
        logAgoraPartner(
          accepted == null
              ? 'call:accepted payload could not be parsed'
              : 'call:accepted parsed OK — callId=${accepted.callId} '
                    'channel=${accepted.channel}',
        );
        return accepted;
      })
      .where((c) => c != null)
      .cast<CallAccepted>();

  /// The user declined a call this partner started.
  Stream<String> get declinedCalls => _realtime.declined
      .map((data) {
        final id = extractCallId(data);
        logAgoraPartner(
          id.isEmpty
              ? 'call:declined payload had no callId'
              : 'call:declined parsed OK — callId=$id',
        );
        return id;
      })
      .where((id) => id.isNotEmpty);

  /// Live earning chunks credited during an active call (`call:earning_credited`).
  Stream<CallEarningCredited> get earningCredits => _realtime.earningCredited
      .map(CallEarningCredited.tryParse)
      .where((e) => e != null)
      .cast<CallEarningCredited>();

  /// Live floating emoji reactions during an active call (`call:emoji`).
  Stream<CallEmojiReaction> get emojiReactions => _realtime.emojiReceived
      .map(CallEmojiReaction.tryParse)
      .where((e) => e != null)
      .cast<CallEmojiReaction>();

  /// Live peer camera/mic toggles during an active call (`call:media_state`).
  Stream<CallMediaState> get mediaStates => _realtime.mediaStateReceived
      .map(CallMediaState.tryParse)
      .where((e) => e != null)
      .cast<CallMediaState>();

  /// Stored partner id (used to skip echoed own emoji broadcasts when
  /// animating optimistically).
  String get partnerId =>
      Json.id(_storage.partnerJson?['_id'] ?? _storage.partnerJson?['id']);

  /// Fetches active free video-call emojis (`GET /partners/calls/emojis`).
  /// Cached per session; failures safely return cached/empty so calls never break.
  Future<List<CallEmojiItem>> fetchCallEmojis({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedEmojis != null) return _cachedEmojis!;
    final client = _client;
    if (client == null) return _cachedEmojis ?? const [];
    try {
      final raw = await client.get(ApiEndpoints.callEmojis);
      final parsed = CallEmojiItem.listFrom(raw);
      _cachedEmojis = parsed;
      return parsed;
    } catch (e) {
      logAgoraPartner('fetchCallEmojis() failed (ignored): $e');
      return _cachedEmojis ?? const [];
    }
  }

  /// Emits a free (`0` diamonds) live emoji reaction over the socket.
  /// Cooldown (`Slow down`) and post-end errors are ignored safely.
  Future<void> sendEmoji(String callId, CallEmojiItem item) async {
    try {
      final ack = await _realtime.sendEmoji(
        callId,
        emojiId: item.id,
        emoji: item.emoji,
      );
      final error = Json.string(Json.map(ack)['error']);
      if (error != null && error.isNotEmpty) {
        logAgoraPartner('call:emoji ack notice: "$error"');
      }
    } catch (e) {
      logAgoraPartner('sendEmoji() failed (ignored): $e');
    }
  }

  /// Emits camera/mic toggle state over `call:media_state`. Safe no-op if
  /// neither flag is provided or if the server rejects the ack.
  Future<void> sendMediaState(
    String callId, {
    bool? isCameraOn,
    bool? isMicOn,
  }) async {
    if (isCameraOn == null && isMicOn == null) return;
    try {
      final ack = await _realtime.sendMediaState(
        callId,
        isCameraOn: isCameraOn,
        isMicOn: isMicOn,
      );
      final error = Json.string(Json.map(ack)['error']);
      if (error != null && error.isNotEmpty) {
        logAgoraPartner('call:media_state ack notice: "$error"');
      }
    } catch (e) {
      logAgoraPartner('sendMediaState() failed (ignored): $e');
    }
  }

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

  /// Starts a call to [userId] from the Users tab. Returns the channel and
  /// this partner's token to join once the user accepts.
  Future<OutgoingCallStart> startCall(String userId) async {
    logAgoraPartner('startCall(): requesting channel/token for userId=$userId');
    final ack = _checked(await _realtime.start(userId));
    final channel = Json.string(ack['channel']) ?? '';
    final token = Json.string(ack['token']) ?? '';
    final callId = extractCallId(ack);
    logAgoraPartner(
      'startCall(): callId="${callId.isEmpty ? 'MISSING' : callId}" '
      'channel="${channel.isEmpty ? 'MISSING' : channel}" '
      'token=${token.isEmpty ? 'MISSING' : '${token.length} chars received'}',
    );
    if (callId.isEmpty || channel.isEmpty || token.isEmpty) {
      logAgoraPartner(
        'startCall(): FAILING — server ack did not include a usable '
        'call id/channel/token',
      );
      throw const ApiException(callJoinFailedMessage);
    }
    return OutgoingCallStart(callId: callId, channel: channel, token: token);
  }

  /// Tells the server this device's Agora join succeeded, so billing and
  /// the partner's earnings for this call can start.
  Future<void> markJoined(String callId, {int intervalSeconds = 60}) async {
    logAgoraPartner(
      'markJoined(): callId=$callId intervalSeconds=$intervalSeconds',
    );
    _checked(await _realtime.joined(callId, intervalSeconds: intervalSeconds));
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
