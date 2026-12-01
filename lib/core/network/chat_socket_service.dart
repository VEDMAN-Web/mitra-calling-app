import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../data/models/chat_message.dart';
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

  ChatSocketTransport? _socket;
  String? _token;
  bool _everConnected = false;
  ChatSocketStatus _status = ChatSocketStatus.disconnected;

  /// Every `message:new` (each one once).
  Stream<IncomingChatMessage> get messages => _messages.stream;

  /// The connection came back after it was lost.
  Stream<void> get reconnected => _reconnected.stream;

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
      ..on('message:new', (data) => _onMessage(socket, data));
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
        const ApiException(
          'No connection. Please try again.',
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
            const ApiException(
              'Unexpected server response.',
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
        throw const ApiException(
          'Message not sent. Please try again.',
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
