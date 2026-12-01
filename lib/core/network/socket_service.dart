import 'dart:async';
import 'dart:math' as math;

import '../storage/session_storage.dart';
import 'api_config.dart';
import 'api_exception.dart';
import 'socket_transport.dart';

/// The app's single realtime connection.
///
/// Screens that need it call [acquire] when they open and [release] when
/// they close; the connection stays up while anyone holds it, so the order
/// screens open and close in never cuts it off. Feature code only listens
/// with [on] and sends with [emitWithAck]. The token comes from
/// [SessionStorage], the same JWT the REST client uses.
///
/// When the connection drops, socket.io retries on its own and this service
/// also retries with backoff (socket.io doesn't retry after the server
/// closes the connection). [reconnected] fires each time it comes back, so
/// screens can reload anything they missed.
class SocketService {
  SocketService({
    required this._storage,
    required this._transport,
    this.ackTimeout = ApiConfig.socketAckTimeout,
  }) {
    _transport.status.listen(_onStatus);
  }

  final SessionStorage _storage;
  final SocketTransport _transport;
  final Duration ackTimeout;

  static const String notConnectedMessage =
      'You are offline. Reconnecting to chat…';
  static const String timeoutMessage =
      'The message could not be sent. Please try again.';

  final StreamController<SocketStatus> _status = StreamController.broadcast();
  final StreamController<void> _reconnected = StreamController.broadcast();

  SocketStatus _current = SocketStatus.disconnected;
  String? _token;
  bool _hasConnected = false;
  Timer? _retry;
  int _retries = 0;
  int _holders = 0;

  bool get isStarted => _token != null;
  bool get isConnected => _transport.isConnected;
  SocketStatus get currentStatus => _current;
  Stream<SocketStatus> get status => _status.stream;

  /// Fires when the connection comes back after a drop.
  Stream<void> get reconnected => _reconnected.stream;

  /// Keeps the connection open until the matching [release].
  void acquire() {
    _holders++;
    _connect();
  }

  /// Closes the connection once the last holder releases it (e.g. on
  /// logout). The server cleans up presence itself.
  void release() {
    if (_holders > 0) _holders--;
    if (_holders == 0) _close();
  }

  /// Connects with the saved token. Reconnects only when needed, and
  /// switches connection if the token changed.
  void _connect() {
    final token = _storage.token;
    if (token == null || token.isEmpty) return;
    if (token == _token) {
      _transport.reconnect();
      return;
    }
    _token = token;
    _hasConnected = false;
    _retries = 0;
    _transport.open(token);
  }

  void _close() {
    _retry?.cancel();
    _token = null;
    _hasConnected = false;
    _transport.close();
  }

  /// App back in the foreground: reconnect if the connection was lost.
  void resume() {
    if (_holders > 0 && !isConnected) _connect();
  }

  /// Payloads of server event [event]. One shared listener per event, so
  /// screens can subscribe and cancel freely without duplicating handlers.
  Stream<dynamic> on(String event) => _transport.on(event);

  /// Emits [event] and completes with the server's acknowledgement.
  ///
  /// Throws an [ApiException] when offline or when no ack arrives within
  /// [ackTimeout]. It fails fast while offline instead of queueing, so a
  /// message is never sent twice after a retry.
  Future<dynamic> emitWithAck(String event, Object data) {
    if (!isConnected) {
      if (_holders > 0) _connect();
      return Future.error(
        const ApiException(notConnectedMessage, type: ApiErrorType.network),
      );
    }
    final completer = Completer<dynamic>();
    _transport.emitWithAck(event, data, (response) {
      if (!completer.isCompleted) completer.complete(response);
    });
    return completer.future.timeout(
      ackTimeout,
      onTimeout: () =>
          throw const ApiException(timeoutMessage, type: ApiErrorType.timeout),
    );
  }

  void _onStatus(SocketStatus status) {
    _current = status;
    if (!_status.isClosed) _status.add(status);
    switch (status) {
      case SocketStatus.connected:
        _retry?.cancel();
        _retries = 0;
        if (_hasConnected && !_reconnected.isClosed) _reconnected.add(null);
        _hasConnected = true;
      case SocketStatus.disconnected:
        _scheduleRetry();
      case SocketStatus.connecting:
        break;
    }
  }

  void _scheduleRetry() {
    if (!isStarted) return;
    _retry?.cancel();
    // 2s, 4s, 8s … capped at 30s.
    final seconds = math.min(30, 2 << math.min(_retries, 4));
    _retries++;
    _retry = Timer(Duration(seconds: seconds), () {
      if (isStarted && !isConnected) _transport.reconnect();
    });
  }

  void dispose() {
    _retry?.cancel();
    _transport.dispose();
    _status.close();
    _reconnected.close();
  }
}
