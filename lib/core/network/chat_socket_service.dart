import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../data/models/chat_message.dart';
import '../../data/models/diamond_balance_response.dart';
import '../constants/app_strings.dart';
import 'api_config.dart';
import 'chat_log.dart';
import 'api_exception.dart';
import 'token_manager.dart';

/// Connection state of the chat socket.
enum ChatSocketStatus { disconnected, connecting, connected }

/// `message:new` from the server: `{conversationId, message: {...}}`.
class IncomingChatMessage {
  const IncomingChatMessage({
    required this.conversationId,
    required this.message,
  });

  final String conversationId;
  final ChatMessage message;

  /// Null when the payload is not a usable `message:new`.
  static IncomingChatMessage? fromPayload(Object? data) {
    if (data is! Map) return null;
    final raw = data['message'];
    if (raw is! Map) return null;
    final json = Map<String, dynamic>.from(raw);
    final conversationId =
        '${data['conversationId'] ?? json['conversationId'] ?? ''}';
    if (conversationId.isEmpty) return null;
    return IncomingChatMessage(
      conversationId: conversationId,
      message: ChatMessage.fromJson(json),
    );
  }
}

/// A call event from the server on the shared socket:
/// `call:accepted {callId, channel}`, `call:declined {callId}`,
/// `call:missed {callId}`, `call:ended {callId, durationSeconds, reason}`.
class CallSocketEvent {
  const CallSocketEvent(this.name, this.data);

  final String name;
  final Map<String, dynamic> data;

  String get callId {
    final direct = data['callId'] ?? data['call_id'] ?? data['id'];
    if (direct != null && '$direct'.isNotEmpty) return '$direct';
    final call = data['call'];
    if (call is Map) return '${call['_id'] ?? call['id'] ?? ''}';
    return '';
  }
}

/// `partner:status_changed {partnerId, status: "online" | "offline",
/// timestamp}`: a partner's availability changed (any partner, not only
/// the ones on screen).
class PartnerStatusChange {
  const PartnerStatusChange({
    required this.partnerId,
    required this.isOnline,
    this.timestamp,
  });

  final String partnerId;
  final bool isOnline;
  final DateTime? timestamp;

  /// Null when the payload is not a usable `partner:status_changed`.
  static PartnerStatusChange? fromPayload(Object? data) {
    if (data is! Map) return null;
    final id = '${data['partnerId'] ?? ''}';
    final status = '${data['status'] ?? ''}'.toLowerCase();
    if (id.isEmpty || (status != 'online' && status != 'offline')) return null;
    return PartnerStatusChange(
      partnerId: id,
      isOnline: status == 'online',
      timestamp: DateTime.tryParse('${data['timestamp'] ?? ''}'),
    );
  }
}

/// Ack of `call:start`: `{call, channel, token, uid?, publisherUid?, isReal?,
/// intervalSeconds?}`.
class CallStartAck {
  const CallStartAck({
    required this.callId,
    required this.channel,
    required this.token,
    this.uid,
    this.publisherUid,
    this.isReal,
    this.intervalSeconds,
    this.freeCallSeconds = 0,
    this.showTimer,
    this.diamondBalance,
  });

  final String callId;
  final String channel;
  final String token;

  /// Agora UID for this user returned by the server (falls back to
  /// `agoraUidFromId(userId)` when omitted).
  final int? uid;

  /// Non-null for legacy cloud-publisher calls; null for normal real-partner
  /// calls and for direct-video fake-partner ring acks.
  final int? publisherUid;

  /// Optional `isReal` flag returned in `call:start` ack (`false` when fake).
  final bool? isReal;

  /// Optional interval seconds for `call:joined`.
  final int? intervalSeconds;

  /// Non-zero (e.g. 30) when this call activates the first-call free trial.
  final int freeCallSeconds;

  /// Optional `showTimer` flag returned by the server (`false` when balance > 100).
  final bool? showTimer;

  /// Optional diamond balance returned by the server.
  final int? diamondBalance;
}

/// Who is calling, from `call:incoming`'s `caller` object.
class IncomingCallCaller {
  const IncomingCallCaller({
    required this.id,
    required this.name,
    required this.avatarUrl,
  });

  final String id;
  final String name;
  final String avatarUrl;
}

/// `call:incoming {callId, channel, caller}`: a partner is calling this
/// user. Fires on every connection, not only while a call screen is open.
class IncomingCall {
  const IncomingCall({
    required this.callId,
    required this.channel,
    required this.caller,
    this.freeCallSeconds = 0,
    this.showTimer,
    this.diamondBalance,
  });

  final String callId;
  final String channel;
  final IncomingCallCaller caller;
  final int freeCallSeconds;
  final bool? showTimer;
  final int? diamondBalance;

  /// Null when the payload is not a usable `call:incoming`.
  static IncomingCall? fromPayload(Object? data) {
    final raw = (data is List && data.isNotEmpty) ? data.first : data;
    if (raw is! Map) return null;
    final callObj = raw['call'];
    final callId =
        '${raw['callId'] ?? raw['call_id'] ?? raw['id'] ?? (callObj is Map ? (callObj['_id'] ?? callObj['id']) : null) ?? ''}';
    final channel = '${raw['channel'] ?? ''}';
    final caller = raw['caller'];
    if (callId.isEmpty || channel.isEmpty || caller is! Map) return null;
    final callerId = '${caller['id'] ?? caller['_id'] ?? ''}';
    if (callerId.isEmpty) return null;
    final rawFreeSeconds = raw['freeCallSeconds'];
    final freeCallSeconds = rawFreeSeconds is num
        ? rawFreeSeconds.toInt()
        : (int.tryParse('$rawFreeSeconds') ?? 0);
    final rawShowTimer = raw['showTimer'];
    return IncomingCall(
      callId: callId,
      channel: channel,
      freeCallSeconds: freeCallSeconds,
      showTimer: rawShowTimer is bool ? rawShowTimer : null,
      diamondBalance: readDiamondBalance(raw),
      caller: IncomingCallCaller(
        id: callerId,
        name: '${caller['name'] ?? ''}',
        avatarUrl: '${caller['avatarUrl'] ?? ''}',
      ),
    );
  }
}

/// Ack of `call:respond`: `{token}` when accepting (the Agora RTC token for
/// this call's channel); empty when declining.
class CallRespondAck {
  const CallRespondAck({
    this.token,
    this.callId,
    this.channel,
    this.uid,
    this.intervalSeconds,
    this.showTimer,
    this.diamondBalance,
  });

  final String? token;
  final String? callId;
  final String? channel;
  final int? uid;
  final int? intervalSeconds;
  final bool? showTimer;
  final int? diamondBalance;
}

/// The few socket operations the chat needs (lets tests use a fake).
abstract class ChatSocketTransport {
  bool get connected;
  void on(String event, void Function(dynamic data) handler);
  void emitWithAck(String event, Object data, void Function(dynamic) ack);
  void connect();
  void dispose();
}

typedef ChatSocketTransportFactory = ChatSocketTransport Function(
  String url,
  String token,
);

/// The one Socket.IO connection of the app (User App chat events).
///
/// - Connects with the saved JWT as `auth.token`; the server joins the
///   socket to `user:<id>` itself (no join/leave events).
/// - Emits `message:send` `{conversationId, text}` and waits for its ack
///   (`{message}` or `{error}`).
/// - Listens to `message:new` `{conversationId, message}` and passes it on
///   through [messages].
/// - Reconnects by itself after a network loss; [reconnected] fires then so
///   screens can reload what arrived while offline.
///
/// Listeners are registered once per connection, and a new connection
/// (e.g. another token) disposes the old one first, so no event is ever
/// delivered twice.
class ChatSocketService {
  ChatSocketService({
    required TokenManager tokenManager,
    String? url,
    ChatSocketTransportFactory? transportFactory,
  }) : _tokens = tokenManager,
       _url = url ?? ApiConfig.baseUrl,
       _factory = transportFactory ?? _IoTransport.new;

  /// No ack within this time: the send fails (the message may still arrive
  /// later through `message:new`).
  static const Duration sendTimeout = Duration(seconds: 15);

  final TokenManager _tokens;
  final String _url;
  final ChatSocketTransportFactory _factory;

  final _messages = StreamController<IncomingChatMessage>.broadcast();
  final _reconnected = StreamController<void>.broadcast();
  final _statuses = StreamController<ChatSocketStatus>.broadcast();
  final _callEvents = StreamController<CallSocketEvent>.broadcast();
  final _partnerStatus = StreamController<PartnerStatusChange>.broadcast();
  final _incomingCalls = StreamController<IncomingCall>.broadcast();

  ChatSocketTransport? _socket;
  String? _token;
  bool _everConnected = false;
  ChatSocketStatus _status = ChatSocketStatus.disconnected;

  /// Every `message:new` (each one once).
  Stream<IncomingChatMessage> get messages => _messages.stream;

  /// The connection came back after it was lost.
  Stream<void> get reconnected => _reconnected.stream;

  /// `partner:status_changed`: each change once (one listener per
  /// connection; screens listen to this stream, never to the socket).
  Stream<PartnerStatusChange> get partnerStatus => _partnerStatus.stream;

  /// `call:accepted`, `call:declined`, `call:missed`, `call:ended`,
  /// `call:diamonds_deducted`.
  Stream<CallSocketEvent> get callEvents => _callEvents.stream;

  /// `call:incoming`: a partner is calling this user. Listened to on every
  /// connection, whether or not a call screen is open.
  Stream<IncomingCall> get incomingCalls => _incomingCalls.stream;

  Stream<ChatSocketStatus> get statusChanges => _statuses.stream;
  ChatSocketStatus get status => _status;
  bool get isConnected => _status == ChatSocketStatus.connected;

  /// Opens the connection with the saved token (does nothing when it is
  /// already open or opening with the same token). No token: closes.
  void connect() {
    final token = _tokens.token;
    if (token == null) {
      ChatLog.log(ChatLog.connect, 'no saved token: not connecting');
      disconnect();
      return;
    }
    final current = _socket;
    if (current != null && token == _token) {
      if (!current.connected) {
        ChatLog.log(ChatLog.connect, 'reconnecting the existing socket');
        _setStatus(ChatSocketStatus.connecting);
        current.connect();
      }
      return;
    }
    _close();
    _token = token;
    _everConnected = false;
    ChatLog.log(
      ChatLog.socket,
      'init url=$_url transport=websocket auth.token=present '
      'userId=${_tokens.userId ?? '-'}',
    );
    final socket = _factory(_url, token);
    _socket = socket;
    // Listeners are registered once, before connecting.
    socket
      ..on('connect', (_) => _onConnected(socket))
      ..on('disconnect', (reason) => _onLost(socket, 'disconnect', reason))
      ..on('connect_error', (e) => _onLost(socket, 'connect_error', e))
      ..on('message:new', (data) => _onMessage(socket, data))
      ..on('partner:status_changed', (data) => _onPartnerStatus(socket, data))
      ..on('call:incoming', (data) => _onIncomingCall(socket, data));
    for (final event in _callEventNames) {
      socket.on(event, (data) => _onCallEvent(socket, event, data));
    }
    _setStatus(ChatSocketStatus.connecting);
    socket.connect();
  }

  /// Closes the connection (logout, Home closed). The server cleans up.
  void disconnect() {
    if (_socket != null) {
      ChatLog.log(ChatLog.connect, 'disconnect (closed by app)');
    }
    _close();
    _setStatus(ChatSocketStatus.disconnected);
  }

  static const _callEventNames = [
    'call:accepted',
    'call:declined',
    'call:missed',
    'call:ended',
    'call:diamonds_deducted',
    'call:free_trial_started',
    'call:low_diamonds',
    'call:next_video',
    'call:emoji',
    'call:media_state',
  ];

  /// `call:start {partnerId}`: rings the partner. Ack
  /// `{call, channel, token, uid?, publisherUid?, intervalSeconds?}`; throws
  /// [ApiException] with the server's reason (offline, busy, not enough
  /// diamonds, ...) on `{error}`.
  Future<CallStartAck> startCall(String partnerId) async {
    final res = await _request('call:start', {'partnerId': partnerId});
    final call = res['call'];
    final callId = call is Map
        ? '${call['_id'] ?? call['id'] ?? ''}'
        : '${res['callId'] ?? ''}';
    final channel = '${res['channel'] ?? ''}';
    final token = '${res['token'] ?? ''}';
    final isReal = res['isReal'] is bool ? res['isReal'] as bool : null;
    if (callId.isEmpty || (isReal != false && (channel.isEmpty || token.isEmpty))) {
      ChatLog.log(ChatLog.error, 'call:start ack without call/channel/token');
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final rawUid = res['uid'];
    final uid = rawUid is num ? rawUid.toInt() : null;
    final rawPublisherUid = res['publisherUid'];
    final publisherUid =
        rawPublisherUid is num ? rawPublisherUid.toInt() : null;
    final rawInterval = res['intervalSeconds'];
    final intervalSeconds = rawInterval is num ? rawInterval.toInt() : null;
    final rawFreeSeconds = res['freeCallSeconds'];
    final freeCallSeconds = rawFreeSeconds is num
        ? rawFreeSeconds.toInt()
        : (int.tryParse('$rawFreeSeconds') ?? 0);
    final rawShowTimer = res['showTimer'];
    return CallStartAck(
      callId: callId,
      channel: channel,
      token: token,
      uid: uid,
      publisherUid: publisherUid,
      isReal: isReal,
      intervalSeconds: intervalSeconds,
      freeCallSeconds: freeCallSeconds,
      showTimer: rawShowTimer is bool ? rawShowTimer : null,
      diamondBalance: readDiamondBalance(res),
    );
  }

  /// `call:end {callId}` (must be sent even when leaving the Agora channel
  /// locally: it stops billing and tells the partner). Ack
  /// `{call, diamondBalance?}`; the balance when sent.
  Future<int?> endCall(String callId) async {
    final res = await _request('call:end', {'callId': callId});
    return readDiamondBalance(res);
  }

  /// `call:respond {callId, accept}`: answers a `call:incoming`. Ack
  /// `{token}` (the Agora RTC token) when accepting; throws [ApiException]
  /// with the server's reason on `{error}`.
  Future<CallRespondAck> respondToCall(String callId, bool accept) async {
    final res = await _request('call:respond', {
      'callId': callId,
      'accept': accept,
    });
    final token = res['token'];
    final rawCall = res['call'];
    final ackCallId =
        '${res['callId'] ?? (rawCall is Map ? (rawCall['_id'] ?? rawCall['id']) : null) ?? ''}'
            .trim();
    final ackChannel = '${res['channel'] ?? ''}'.trim();
    final rawUid = res['uid'];
    final rawInterval = res['intervalSeconds'];
    final rawShowTimer = res['showTimer'];
    return CallRespondAck(
      token: token is String ? token : null,
      callId: ackCallId.isEmpty ? null : ackCallId,
      channel: ackChannel.isEmpty ? null : ackChannel,
      uid: rawUid is num ? rawUid.toInt() : null,
      intervalSeconds: rawInterval is num ? rawInterval.toInt() : null,
      showTimer: rawShowTimer is bool ? rawShowTimer : null,
      diamondBalance: readDiamondBalance(res),
    );
  }

  /// `call:joined {callId, intervalSeconds?}`: tells the server this device's
  /// Agora join succeeded (sent once, right after `onJoinChannelSuccess`).
  /// Per-minute billing never starts until both sides send this. Any ack error
  /// is logged, not thrown: a missed `call:joined` is the server's problem to
  /// surface (no billing happens), not one the call screen need show.
  Future<void> emitJoined(String callId, {int? intervalSeconds}) async {
    try {
      await _request('call:joined', {
        'callId': callId,
        if (intervalSeconds != null) 'intervalSeconds': intervalSeconds,
      });
    } catch (e, stack) {
      ChatLog.failure('call:joined failed', e, stack);
    }
  }

  /// `call:decline_continue {callId}`: notifies the server when the user
  /// closes (`×`) the low-diamond warning popup without cutting the current
  /// minute early, so the server ends the call at the end of the minute.
  Future<void> declineContinue(String callId) async {
    try {
      await _request('call:decline_continue', {'callId': callId});
    } catch (e, stack) {
      ChatLog.failure('call:decline_continue failed', e, stack);
    }
  }

  /// `call:emoji {callId, emojiId, emoji}`: sends a free floating reaction
  /// during an ongoing call. Expected rate-limit / state acks (`Slow down`,
  /// `Call is not ongoing`) are ignored gracefully.
  Future<void> sendCallEmoji({
    required String callId,
    required String emojiId,
    required String emoji,
  }) async {
    try {
      await _request('call:emoji', {
        'callId': callId,
        if (emojiId.isNotEmpty) 'emojiId': emojiId,
        'emoji': emoji,
      });
    } catch (e, stack) {
      ChatLog.failure('call:emoji failed', e, stack);
    }
  }

  /// `call:media_state {callId, isCameraOn?, isMicOn?}`: syncs local camera/mic
  /// state to the partner during an ongoing real-to-real video call.
  Future<void> sendCallMediaState({
    required String callId,
    bool? isCameraOn,
    bool? isMicOn,
  }) async {
    if (callId.isEmpty || (isCameraOn == null && isMicOn == null)) return;
    try {
      await _request('call:media_state', {
        'callId': callId,
        if (isCameraOn != null) 'isCameraOn': isCameraOn,
        if (isMicOn != null) 'isMicOn': isMicOn,
      });
    } catch (e, stack) {
      ChatLog.failure('call:media_state failed', e, stack);
    }
  }

  /// Emits [event] with an ack: the ack map, or [ApiException] on `{error}`,
  /// no connection or no ack.
  Future<Map<String, dynamic>> _request(
    String event,
    Map<String, dynamic> payload,
  ) {
    final socket = _socket;
    if (socket == null || !socket.connected) {
      ChatLog.log(
        ChatLog.error,
        '$event not sent: socket ${socket == null ? 'not created' : 'not connected'}',
      );
      return Future.error(
        ApiException(
          AppStrings.socketNoConnection,
          type: ApiErrorType.noConnection,
        ),
      );
    }
    final completer = Completer<Map<String, dynamic>>();
    ChatLog.log(ChatLog.socket, 'emit $event $payload');
    socket.emitWithAck(event, payload, (res) {
      ChatLog.log(
        ChatLog.socket,
        '$event ack: ${res is Map && res['error'] != null ? 'error="${res['error']}"' : 'ok'}',
      );
      if (completer.isCompleted) return;
      if (res is! Map) {
        completer.completeError(
          ApiException(
            AppStrings.unexpectedServerResponse,
            type: ApiErrorType.parsing,
          ),
        );
      } else if (res['error'] != null) {
        completer.completeError(
          ApiException('${res['error']}', type: ApiErrorType.client),
        );
      } else {
        completer.complete(Map<String, dynamic>.from(res));
      }
    });
    return completer.future.timeout(
      sendTimeout,
      onTimeout: () => throw ApiException(
        AppStrings.socketNoResponse,
        type: ApiErrorType.timeout,
      ),
    );
  }

  void _onPartnerStatus(ChatSocketTransport socket, Object? data) {
    if (!identical(socket, _socket)) return;
    final change = PartnerStatusChange.fromPayload(data);
    if (change == null) {
      ChatLog.log(ChatLog.error, 'partner:status_changed with a bad payload');
      return;
    }
    ChatLog.log(
      'PARTNER_STATUS',
      'partner ${change.partnerId} -> ${change.isOnline ? 'online' : 'offline'}',
    );
    _partnerStatus.add(change);
  }

  void _onIncomingCall(ChatSocketTransport socket, Object? data) {
    if (!identical(socket, _socket)) return;
    final call = IncomingCall.fromPayload(data);
    if (call == null) {
      ChatLog.log(ChatLog.error, 'call:incoming with an unusable payload');
      return;
    }
    ChatLog.log(
      ChatLog.agora,
      'call:incoming callId=${call.callId} channel=${call.channel} '
      'callerId=${call.caller.id} callerName=${call.caller.name}',
    );
    _incomingCalls.add(call);
  }

  void _onCallEvent(ChatSocketTransport socket, String event, Object? data) {
    if (!identical(socket, _socket)) return;
    final raw = (data is List && data.isNotEmpty) ? data.first : data;
    ChatLog.log(ChatLog.socket, '$event received: $raw');
    _callEvents.add(
      CallSocketEvent(
        event,
        raw is Map ? Map<String, dynamic>.from(raw) : const {},
      ),
    );
  }

  /// `message:send`; returns the saved message from the ack. Throws
  /// [ApiException] when not connected, on an `{error}` ack or no ack.
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String text,
  }) {
    final socket = _socket;
    if (socket == null || !socket.connected) {
      ChatLog.log(
        ChatLog.send,
        'not sent: socket ${socket == null ? 'not created' : 'not connected'} '
        '(status=${_status.name})',
      );
      return Future.error(
        ApiException(
          AppStrings.socketNoConnection,
          type: ApiErrorType.noConnection,
        ),
      );
    }
    final completer = Completer<ChatMessage>();
    ChatLog.log(
      ChatLog.send,
      'emit message:send {conversationId: $conversationId, '
      'text: (${text.length} chars)}',
    );
    socket.emitWithAck(
      'message:send',
      {'conversationId': conversationId, 'text': text},
      (res) {
        ChatLog.log(ChatLog.send, 'ack: ${_ackSummary(res)}');
        if (completer.isCompleted) return;
        if (res is Map && res['error'] != null) {
          completer.completeError(
            ApiException('${res['error']}', type: ApiErrorType.client),
          );
          return;
        }
        final message = res is Map ? res['message'] : null;
        if (message is! Map) {
          completer.completeError(
            ApiException(
              AppStrings.unexpectedServerResponse,
              type: ApiErrorType.parsing,
            ),
          );
          return;
        }
        completer.complete(
          ChatMessage.fromJson(Map<String, dynamic>.from(message)),
        );
      },
    );
    return completer.future.timeout(
      sendTimeout,
      onTimeout: () {
        ChatLog.log(
          ChatLog.error,
          'message:send: no ack within ${sendTimeout.inSeconds}s',
        );
        throw ApiException(
          AppStrings.messageNotSent,
          type: ApiErrorType.timeout,
        );
      },
    );
  }

  static String _ackSummary(Object? res) {
    if (res is! Map) return 'unexpected ${res.runtimeType}';
    if (res['error'] != null) return 'error="${res['error']}"';
    final m = res['message'];
    return m is Map ? 'message _id=${m['_id']}' : 'no message';
  }

  void _onConnected(ChatSocketTransport socket) {
    if (!identical(socket, _socket)) return;
    ChatLog.log(
      ChatLog.connect,
      _everConnected ? 'reconnected' : 'connected to $_url',
    );
    // No join event exists: the server puts this socket in user:<id> itself.
    ChatLog.log(
      ChatLog.joinRoom,
      'auto-joined by server: room user:${_tokens.userId ?? '?'} '
      '(no client join event in the documentation)',
    );
    _setStatus(ChatSocketStatus.connected);
    if (_everConnected) _reconnected.add(null);
    _everConnected = true;
  }

  void _onLost(ChatSocketTransport socket, String event, Object? detail) {
    if (!identical(socket, _socket)) return;
    ChatLog.log(
      event == 'connect_error' ? ChatLog.error : ChatLog.connect,
      '$event: $detail (will retry)',
    );
    // Socket.IO keeps retrying by itself.
    _setStatus(ChatSocketStatus.connecting);
  }

  void _onMessage(ChatSocketTransport socket, Object? data) {
    if (!identical(socket, _socket)) return;
    final incoming = IncomingChatMessage.fromPayload(data);
    if (incoming == null) {
      ChatLog.log(ChatLog.error, 'message:new with an unusable payload');
      return;
    }
    final m = incoming.message;
    ChatLog.log(
      ChatLog.receive,
      'message:new conversationId=${incoming.conversationId} _id=${m.id} '
      'type=${m.type.name} from=${m.fromMe ? 'user' : 'partner'}',
    );
    _messages.add(incoming);
  }

  void _close() {
    final socket = _socket;
    _socket = null;
    _token = null;
    _everConnected = false;
    socket?.dispose();
  }

  void _setStatus(ChatSocketStatus status) {
    if (_status == status) return;
    _status = status;
    _statuses.add(status);
  }

  Future<void> dispose() async {
    _close();
    await _messages.close();
    await _reconnected.close();
    await _statuses.close();
    await _callEvents.close();
    await _partnerStatus.close();
    await _incomingCalls.close();
  }
}

/// [ChatSocketTransport] over `socket_io_client` (websocket transport,
/// JWT in `auth.token`, automatic reconnection).
class _IoTransport implements ChatSocketTransport {
  _IoTransport(String url, String token)
    : _socket = io.io(
        url,
        io.OptionBuilder()
            .setTransports(['websocket'])
            .setAuth({'token': token})
            .disableAutoConnect()
            .enableForceNew()
            .enableReconnection()
            .build(),
      );

  final io.Socket _socket;

  @override
  bool get connected => _socket.connected;

  @override
  void on(String event, void Function(dynamic data) handler) =>
      _socket.on(event, handler);

  @override
  void emitWithAck(String event, Object data, void Function(dynamic) ack) =>
      _socket.emitWithAck(event, data, ack: ([dynamic res]) => ack(res));

  @override
  void connect() => _socket.connect();

  @override
  void dispose() => _socket.dispose();
}
