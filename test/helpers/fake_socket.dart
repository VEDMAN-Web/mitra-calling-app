import 'dart:async';

import 'package:mitra_partner_app/core/network/socket_transport.dart';

/// In-memory Socket.IO server for tests. Connects instantly, records every
/// emit, acks `message:send` like the real server (override with
/// [onEmit]), and lets tests push server events with [serverEmit].
class FakeSocketTransport implements SocketTransport {
  final StreamController<SocketStatus> _status = StreamController.broadcast(
    sync: true,
  );
  final Map<String, StreamController<dynamic>> _events = {};
  final Map<String, int> _listeners = {};

  bool _connected = false;
  int _saved = 0;

  /// Tokens passed to [open], in order.
  final List<String> openedWith = [];
  int closeCount = 0;
  int reconnectCount = 0;

  /// `(event, payload)` for every emit.
  final List<(String, Object)> emitted = [];

  /// Builds the ack for an emit; return null to never ack.
  Object? Function(String event, Map<String, dynamic> data)? onEmit;

  /// While false, [open] and [reconnect] don't connect (server unreachable).
  bool reachable = true;

  @override
  bool get isConnected => _connected;

  @override
  Stream<SocketStatus> get status => _status.stream;

  /// Live subscriptions to [event] across the app.
  int listenerCount(String event) => _listeners[event] ?? 0;

  @override
  void open(String token) {
    openedWith.add(token);
    _status.add(SocketStatus.connecting);
    if (reachable) _setConnected(true);
  }

  @override
  void reconnect() {
    reconnectCount++;
    if (_connected || !reachable) return;
    _setConnected(true);
  }

  @override
  void close() {
    closeCount++;
    _setConnected(false);
  }

  /// The network dropped.
  void drop() => _setConnected(false);

  /// The network is back.
  void restore() {
    reachable = true;
    _setConnected(true);
  }

  /// The server sends [event] with [data].
  void serverEmit(String event, Object data) => _events[event]?.add(data);

  @override
  Stream<dynamic> on(String event) => _events
      .putIfAbsent(event, () => StreamController<dynamic>.broadcast(sync: true))
      .stream
      .transform(_counted(event));

  /// Counts each subscription (a broadcast controller only reports the
  /// first listen and last cancel). Each [on] call returns a fresh stream,
  /// which is how the app uses it.
  StreamTransformer<dynamic, dynamic> _counted(String event) =>
      StreamTransformer.fromBind((source) {
        late StreamSubscription<dynamic> sub;
        late StreamController<dynamic> out;
        out = StreamController<dynamic>(
          sync: true,
          onListen: () {
            _listeners[event] = (_listeners[event] ?? 0) + 1;
            sub = source.listen(out.add, onError: out.addError);
          },
          onCancel: () {
            _listeners[event] = (_listeners[event] ?? 1) - 1;
            return sub.cancel();
          },
        );
        return out.stream;
      });

  @override
  void emitWithAck(String event, Object data, void Function(dynamic) ack) {
    emitted.add((event, data));
    final map = Map<String, dynamic>.from(data as Map);
    final reply = onEmit != null
        ? onEmit!(event, map)
        : _defaultAck(event, map);
    if (reply != null) scheduleMicrotask(() => ack(reply));
  }

  /// What the real server acks for each event this app emits.
  Map<String, dynamic> _defaultAck(String event, Map<String, dynamic> data) =>
      switch (event) {
        'call:respond' when data['accept'] == true => {
          'call': {'_id': data['callId'], 'status': 'accepted'},
          'channel': 'call_${data['callId']}',
          'token': 'agora-token-${data['callId']}',
        },
        'call:respond' => {
          'call': {'_id': data['callId'], 'status': 'declined'},
        },
        'call:end' => {
          'call': {'_id': data['callId'], 'status': 'ended'},
        },
        'call:joined' => {'ok': true},
        'call:start' => {
          'call': {'_id': 'call-${data['userId']}'},
          'channel': 'call_call-${data['userId']}',
          'token': 'agora-token-call-${data['userId']}',
        },
        _ => {
          'message': savedMessage(
            id: 'sent-${++_saved}',
            conversationId: data['conversationId'] as String,
            text: data['text'] as String,
          ),
        },
      };

  static Map<String, dynamic> savedMessage({
    required String id,
    required String conversationId,
    required String text,
    String senderRole = 'partner',
    DateTime? at,
  }) => {
    '_id': id,
    'conversationId': conversationId,
    'senderRole': senderRole,
    'type': 'text',
    'text': text,
    'createdAt': (at ?? DateTime.now().toUtc()).toIso8601String(),
  };

  void _setConnected(bool value) {
    _connected = value;
    _status.add(value ? SocketStatus.connected : SocketStatus.disconnected);
  }

  @override
  void dispose() {}
}
