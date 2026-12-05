import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/data/models/chat_message.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';
import 'package:mitra_user_app/features/chat_details/bloc/chat_details_bloc.dart';
import 'package:mitra_user_app/features/chats/bloc/chats_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A socket the test drives: records emits, plays server events.
class _FakeTransport implements ChatSocketTransport {
  _FakeTransport(this.url, this.token);

  final String url;
  final String token;
  final Map<String, List<void Function(dynamic)>> handlers = {};
  final List<(String, Object)> emits = [];
  final List<void Function(dynamic)> acks = [];
  bool _connected = false;
  bool disposed = false;
  int connectCalls = 0;

  @override
  bool get connected => _connected;

  @override
  void on(String event, void Function(dynamic data) handler) =>
      (handlers[event] ??= []).add(handler);

  @override
  void emitWithAck(String event, Object data, void Function(dynamic) ack) {
    emits.add((event, data));
    acks.add(ack);
  }

  @override
  void connect() => connectCalls++;

  @override
  void dispose() {
    disposed = true;
    _connected = false;
  }

  void serverEmit(String event, [Object? data]) {
    if (event == 'connect') _connected = true;
    if (event == 'disconnect') _connected = false;
    for (final h in [...?handlers[event]]) {
      h(data);
    }
  }
}

/// Answers `GET /api/chats` and `/messages` from lists the test sets.
class _Api extends Fake implements ApiService {
  List<Map<String, dynamic>> conversations = [];
  Map<String, List<Map<String, dynamic>>> messages = {};
  final List<String> gets = [];

  /// POST bodies; `/api/chats/message` creates conversation [newId].
  final List<(String, Object?)> posts = [];
  String newId = 'c-new';

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    posts.add((path, data));
    final body = data! as Map;
    return ApiResponse(
      statusCode: 201,
      data: {
        'conversationId': newId,
        'message': _msg(
          'rest-${posts.length}',
          newId,
          text: '${body['message']}',
          sender: 'user',
        ),
      },
    );
  }

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    gets.add(path);
    if (path == '/api/chats') {
      return ApiResponse(
        statusCode: 200,
        data: {'conversations': conversations},
      );
    }
    final id = path.split('/')[3];
    return ApiResponse(
      statusCode: 200,
      data: {'page': 1, 'limit': 30, 'messages': messages[id] ?? []},
    );
  }
}

Map<String, dynamic> _msg(
  String id,
  String conversationId, {
  String text = 'hi',
  String sender = 'partner',
  String at = '2026-12-01T10:00:00Z',
}) => {
  '_id': id,
  'conversationId': conversationId,
  'senderRole': sender,
  'type': 'text',
  'text': text,
  'createdAt': at,
};

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late TokenManager tokens;
  late List<_FakeTransport> sockets;
  late ChatSocketService service;
  late _Api api;
  late ChatRepository repo;

  _FakeTransport socket() => sockets.last;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tokens = TokenManager(await SharedPreferences.getInstance());
    await tokens.saveSession(token: 'jwt-1', userId: 'u1', isGuest: false);
    sockets = [];
    service = ChatSocketService(
      tokenManager: tokens,
      url: 'https://host',
      transportFactory: (url, token) {
        final s = _FakeTransport(url, token);
        sockets.add(s);
        return s;
      },
    );
    api = _Api();
    repo = ChatRepository(apiService: api, socket: service);
  });

  tearDown(() => service.dispose());

  group('ChatSocketService', () {
    test('connects with the saved JWT; a second connect reuses it', () {
      service.connect();
      expect(sockets, hasLength(1));
      expect(socket().url, 'https://host');
      expect(socket().token, 'jwt-1');
      socket().serverEmit('connect');
      expect(service.isConnected, isTrue);
      service.connect();
      expect(sockets, hasLength(1), reason: 'no duplicate connection');
      expect(socket().handlers['message:new'], hasLength(1));
    });

    test('no token: does not connect', () async {
      await tokens.clearToken();
      service.connect();
      expect(sockets, isEmpty);
      expect(service.status, ChatSocketStatus.disconnected);
    });

    test('message:new is parsed and delivered once', () async {
      service.connect();
      socket().serverEmit('connect');
      final got = <IncomingChatMessage>[];
      final sub = service.messages.listen(got.add);
      socket().serverEmit('message:new', {
        'conversationId': 'c1',
        'message': _msg('m1', 'c1', text: 'Namaste'),
      });
      socket().serverEmit('message:new', {'bad': true});
      await _settle();
      expect(got, hasLength(1));
      expect(got.single.conversationId, 'c1');
      expect(got.single.message.text, 'Namaste');
      expect(got.single.message.fromMe, isFalse);
      await sub.cancel();
    });

    test('call records arrive as call messages', () async {
      service.connect();
      socket().serverEmit('connect');
      final got = <IncomingChatMessage>[];
      final sub = service.messages.listen(got.add);
      socket().serverEmit('message:new', {
        'conversationId': 'c1',
        'message': {
          '_id': 'm9',
          'senderRole': 'user',
          'type': 'call',
          'call': {
            'status': 'answered',
            'callerRole': 'user',
            'durationSeconds': 42,
          },
          'createdAt': '2026-12-01T10:00:00Z',
        },
      });
      await _settle();
      expect(got.single.message.type, ChatMessageType.call);
      expect(got.single.message.callSeconds, 42);
      await sub.cancel();
    });

    test('message:send payload; ack {message} returns the saved one', () async {
      service.connect();
      socket().serverEmit('connect');
      final future = service.sendMessage(conversationId: 'c1', text: 'Hello');
      expect(socket().emits.single.$1, 'message:send');
      expect(socket().emits.single.$2, {
        'conversationId': 'c1',
        'text': 'Hello',
      });
      socket().acks.single({
        'message': _msg('m2', 'c1', text: 'Hello', sender: 'user'),
      });
      final saved = await future;
      expect(saved.id, 'm2');
      expect(saved.fromMe, isTrue);
    });

    test('ack {error} fails with that message', () async {
      service.connect();
      socket().serverEmit('connect');
      final future = service.sendMessage(conversationId: 'c1', text: 'x');
      socket().acks.single({'error': 'You are blocked by this partner'});
      await expectLater(
        future,
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'You are blocked by this partner',
          ),
        ),
      );
    });

    test('not connected: send fails without emitting', () async {
      service.connect();
      await expectLater(
        service.sendMessage(conversationId: 'c1', text: 'x'),
        throwsA(isA<ApiException>()),
      );
      expect(socket().emits, isEmpty);
    });

    test(
      'reconnect after a loss fires reconnected (not the first connect)',
      () async {
        var count = 0;
        final sub = service.reconnected.listen((_) => count++);
        service.connect();
        socket().serverEmit('connect');
        await _settle();
        expect(count, 0);
        socket().serverEmit('disconnect');
        expect(service.status, ChatSocketStatus.connecting);
        socket().serverEmit('connect');
        await _settle();
        expect(count, 1);
        await sub.cancel();
      },
    );

    test('new token: old socket disposed, its events ignored', () async {
      final got = <IncomingChatMessage>[];
      final sub = service.messages.listen(got.add);
      service.connect();
      final old = socket();
      old.serverEmit('connect');
      await tokens.saveToken('jwt-2');
      service.connect();
      expect(old.disposed, isTrue);
      expect(sockets, hasLength(2));
      expect(socket().token, 'jwt-2');
      old.serverEmit('message:new', {
        'conversationId': 'c1',
        'message': _msg('m1', 'c1'),
      });
      await _settle();
      expect(got, isEmpty);
      await sub.cancel();
    });

    test(
      'emitJoined sends call:joined and resolves even on an error ack '
      '(logged, never thrown)',
      () async {
        service.connect();
        socket().serverEmit('connect');
        final future = service.emitJoined('call1');
        expect(socket().emits.single.$1, 'call:joined');
        expect(socket().emits.single.$2, {'callId': 'call1'});
        socket().acks.single({'error': 'Call is not ongoing'});
        await expectLater(future, completes);
      },
    );

    test('disconnect closes the socket', () {
      service.connect();
      socket().serverEmit('connect');
      service.disconnect();
      expect(socket().disposed, isTrue);
      expect(service.status, ChatSocketStatus.disconnected);
    });
  });

  group('ChatDetailsBloc (live)', () {
    setUp(() {
      service.connect();
      socket().serverEmit('connect');
      api.messages['c1'] = [_msg('m1', 'c1', at: '2026-12-01T09:00:00Z')];
    });

    Future<ChatDetailsBloc> open(String id, {String partnerId = 'p1'}) async {
      final bloc = ChatDetailsBloc(
        repository: repo,
        conversationId: id,
        partnerId: partnerId,
      )..add(const ChatDetailsLoaded());
      await _settle();
      await _settle();
      return bloc;
    }

    test('message:new of this chat is appended; other chats ignored; '
        'the same message twice shows once', () async {
      final bloc = await open('c1');
      final live = {
        'conversationId': 'c1',
        'message': _msg('m2', 'c1', text: 'Live!'),
      };
      socket().serverEmit('message:new', live);
      socket().serverEmit('message:new', live);
      socket().serverEmit('message:new', {
        'conversationId': 'c2',
        'message': _msg('m3', 'c2'),
      });
      await _settle();
      expect(bloc.state.messages.map((m) => m.id), ['m1', 'm2']);
      await bloc.close();
    });

    test('send: isSending, then the acked message (no duplicate when '
        'message:new repeats it)', () async {
      final bloc = await open('c1');
      bloc.add(const ChatDetailsMessageSent('  Hello  '));
      await _settle();
      expect(bloc.state.isSending, isTrue);
      expect(socket().emits.single.$2, {
        'conversationId': 'c1',
        'text': 'Hello',
      });
      final saved = _msg('m5', 'c1', text: 'Hello', sender: 'user');
      socket().acks.single({'message': saved});
      socket().serverEmit('message:new', {
        'conversationId': 'c1',
        'message': saved,
      });
      await _settle();
      await _settle();
      expect(bloc.state.isSending, isFalse);
      expect(bloc.state.sendError, isNull);
      expect(bloc.state.messages.map((m) => m.id), ['m1', 'm5']);
      expect(bloc.state.messages.last.fromMe, isTrue);
      await bloc.close();
    });

    test('send failure is reported; empty text is not sent', () async {
      final bloc = await open('c1');
      bloc.add(const ChatDetailsMessageSent('   '));
      await _settle();
      expect(socket().emits, isEmpty);
      bloc.add(const ChatDetailsMessageSent('Hi'));
      await _settle();
      socket().acks.single({'error': 'Blocked'});
      await _settle();
      expect(bloc.state.isSending, isFalse);
      expect(bloc.state.sendError, 'Blocked');
      await bloc.close();
    });

    test('reconnect reloads the newest page and merges it', () async {
      final bloc = await open('c1');
      api.messages['c1'] = [
        _msg('m1', 'c1', at: '2026-12-01T09:00:00Z'),
        _msg('m7', 'c1', text: 'while offline', at: '2026-12-01T09:30:00Z'),
      ];
      socket().serverEmit('disconnect');
      socket().serverEmit('connect');
      await _settle();
      await _settle();
      expect(bloc.state.messages.map((m) => m.id), ['m1', 'm7']);
      await bloc.close();
    });

    test('no conversation yet: the first message with the partner is '
        'adopted and later sends use its id', () async {
      final bloc = await open('', partnerId: 'p9');
      api.conversations = [
        {
          'id': 'c9',
          'other': {'id': 'p9', 'name': 'Riya'},
        },
      ];
      socket().serverEmit('message:new', {
        'conversationId': 'c9',
        'message': _msg('m1', 'c9', text: 'Hello ji'),
      });
      await _settle();
      await _settle();
      expect(bloc.conversationId, 'c9');
      expect(bloc.state.messages.single.text, 'Hello ji');
      await bloc.close();
    });

    test('no conversation yet (from Profile Details): the first message '
        'goes to POST /api/chats/message as user, creating it; the next one '
        'uses message:send with the new id', () async {
      api.newId = 'c-new';
      final bloc = await open('', partnerId: 'p9');
      bloc.add(const ChatDetailsMessageSent('Namaste'));
      await _settle();
      await _settle();
      await _settle();
      expect(api.posts.single.$1, '/api/chats/message');
      expect(api.posts.single.$2, {
        'partnerId': 'p9',
        'message': 'Namaste',
        'chatRole': 'user',
      });
      expect(bloc.conversationId, 'c-new');
      expect(bloc.state.sendError, isNull);
      expect(bloc.state.messages.single.text, 'Namaste');
      expect(socket().emits, isEmpty);
      // Its broadcast arrives too: shown once.
      socket().serverEmit('message:new', {
        'conversationId': 'c-new',
        'message': _msg('rest-1', 'c-new', text: 'Namaste', sender: 'user'),
      });
      await _settle();
      expect(bloc.state.messages, hasLength(1));

      bloc.add(const ChatDetailsMessageSent('Second'));
      await _settle();
      expect(socket().emits.single.$2, {
        'conversationId': 'c-new',
        'text': 'Second',
      });
      await bloc.close();
    });

    test('socket down: send falls back to POST /api/chats/message', () async {
      final bloc = await open('c1');
      socket().serverEmit('disconnect');
      api.newId = 'c1';
      bloc.add(const ChatDetailsMessageSent('Offline hi'));
      await _settle();
      await _settle();
      expect(socket().emits, isEmpty);
      expect(api.posts.single.$2, {
        'partnerId': 'p1',
        'message': 'Offline hi',
        'chatRole': 'user',
      });
      expect(bloc.state.messages.last.text, 'Offline hi');
      expect(bloc.state.sendError, isNull);
      await bloc.close();
    });

    test('closed chat screens leave no listener behind', () async {
      for (var i = 0; i < 3; i++) {
        final bloc = await open('c1');
        await bloc.close();
      }
      final bloc = await open('c1');
      socket().serverEmit('message:new', {
        'conversationId': 'c1',
        'message': _msg('m2', 'c1'),
      });
      await _settle();
      expect(bloc.state.messages.map((m) => m.id), ['m1', 'm2']);
      await bloc.close();
    });
  });

  group('ChatsBloc (live)', () {
    test('message:new reloads the list (last message, unread)', () async {
      service.connect();
      socket().serverEmit('connect');
      api.conversations = [
        {
          'id': 'c1',
          'other': {'id': 'p1', 'name': 'Riya'},
          'lastMessage': {'text': 'old'},
          'unreadCount': 0,
        },
      ];
      final bloc = ChatsBloc(repository: repo)..add(const ChatsLoaded());
      await _settle();
      await _settle();
      expect(bloc.state.chats.single.message, 'old');
      api.conversations = [
        {
          'id': 'c1',
          'other': {'id': 'p1', 'name': 'Riya'},
          'lastMessage': {'text': 'new one'},
          'unreadCount': 1,
        },
      ];
      socket().serverEmit('message:new', {
        'conversationId': 'c1',
        'message': _msg('m2', 'c1', text: 'new one'),
      });
      await _settle();
      await _settle();
      expect(bloc.state.chats.single.message, 'new one');
      expect(bloc.state.chats.single.unread, 1);
      await bloc.close();
    });
  });
}
