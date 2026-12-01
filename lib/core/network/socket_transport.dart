import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

/// Connection state of the realtime socket.
enum SocketStatus { disconnected, connecting, connected }

/// The raw realtime connection. [SocketService] drives it; tests swap in a
/// fake.
abstract class SocketTransport {
  bool get isConnected;

  /// Every status change reported by the connection.
  Stream<SocketStatus> get status;

  /// Opens a new connection authenticated with [token], dropping any
  /// previous one.
  void open(String token);

  /// Reconnects the current connection if it dropped. No-op when connected.
  void reconnect();

  /// Closes the connection. [open] can start a new one later.
  void close();

  /// Payloads of server event [event]. Safe to call many times: the
  /// underlying socket handler is registered once per event name.
  Stream<dynamic> on(String event);

  /// Emits [event] and calls [ack] with the server's acknowledgement.
  void emitWithAck(String event, Object data, void Function(dynamic) ack);

  void dispose();
}

/// [SocketTransport] backed by `socket_io_client`.
///
/// The JWT goes in `auth.token` and the server joins the socket to the
/// partner's room on connect, so no join or leave events are sent.
class SocketIoTransport implements SocketTransport {
  SocketIoTransport(this.url, {this.log = kDebugMode});

  final String url;
  final bool log;

  io.Socket? _socket;
  final StreamController<SocketStatus> _status = StreamController.broadcast();
  final Map<String, StreamController<dynamic>> _events = {};

  @override
  bool get isConnected => _socket?.connected ?? false;

  @override
  Stream<SocketStatus> get status => _status.stream;

  @override
  void open(String token) {
    _socket?.dispose();
    final socket = io.io(
      url,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          // A fresh manager, so a new token is never served by a cached one.
          .enableForceNew()
          .disableAutoConnect()
          .enableReconnection()
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(10000)
          .build(),
    );
    socket
      ..onConnect((_) {
        _log('connected');
        _emitStatus(SocketStatus.connected);
      })
      ..onDisconnect((reason) {
        _log('disconnected: $reason');
        _emitStatus(SocketStatus.disconnected);
      })
      ..onConnectError((error) {
        _log('connect error: $error');
        _emitStatus(SocketStatus.disconnected);
      });
    // Re-attach every event already asked for.
    for (final entry in _events.entries) {
      socket.on(entry.key, (data) => _deliver(entry.key, data));
    }
    _socket = socket;
    _emitStatus(SocketStatus.connecting);
    socket.connect();
  }

  @override
  void reconnect() {
    final socket = _socket;
    if (socket == null || socket.connected) return;
    _emitStatus(SocketStatus.connecting);
    socket.connect();
  }

  @override
  void close() {
    _socket?.dispose();
    _socket = null;
    _emitStatus(SocketStatus.disconnected);
  }

  @override
  Stream<dynamic> on(String event) {
    final existing = _events[event];
    if (existing != null) return existing.stream;
    final controller = StreamController<dynamic>.broadcast();
    _events[event] = controller;
    _socket?.on(event, (data) => _deliver(event, data));
    return controller.stream;
  }

  @override
  void emitWithAck(String event, Object data, void Function(dynamic) ack) {
    _log('emit $event');
    // The server may ack with no arguments, so the argument is optional.
    _socket?.emitWithAck(
      event,
      data,
      ack: ([dynamic response]) => ack(response),
    );
  }

  @override
  void dispose() {
    _socket?.dispose();
    _socket = null;
    _status.close();
    for (final controller in _events.values) {
      controller.close();
    }
    _events.clear();
  }

  void _deliver(String event, dynamic data) {
    _log('event $event');
    final controller = _events[event];
    if (controller != null && !controller.isClosed) controller.add(data);
  }

  void _emitStatus(SocketStatus status) {
    if (!_status.isClosed) _status.add(status);
  }

  void _log(String message) {
    if (log) debugPrint('[socket] $message');
  }
}
