import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/data/models/call_emoji.dart';
import 'package:mitra_user_app/data/models/call_token.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/permission_repository.dart';
import 'package:mitra_user_app/data/repositories/real_call_repository.dart';
import 'package:mitra_user_app/features/real_call/bloc/real_call_bloc.dart';
import 'package:mitra_user_app/features/real_call/view/real_call_screen.dart';
import 'package:mitra_user_app/features/video_call/view/video_call_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _partner = ProfileModel(id: 'p1', name: 'Meera', isReal: true);

class _FakeApi extends Fake implements ApiService {
  List<Map<String, dynamic>> emojisPayload = [
    {'id': 'e2', 'emoji': '🔥', 'label': 'Fire', 'sortOrder': 2},
    {'id': 'e1', 'emoji': '❤️', 'label': 'Love', 'sortOrder': 1},
  ];
  final List<String> getPaths = [];

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    getPaths.add(path);
    if (path == '/api/calls/emojis') {
      return ApiResponse(statusCode: 200, data: {'emojis': emojisPayload});
    }
    return const ApiResponse(statusCode: 200, data: {});
  }
}

class _FakeTransport implements ChatSocketTransport {
  final Map<String, List<void Function(dynamic)>> handlers = {};
  final List<(String, Map<dynamic, dynamic>)> emits = [];
  final List<void Function(dynamic)> acks = [];
  bool _connected = false;

  @override
  bool get connected => _connected;

  @override
  void on(String event, void Function(dynamic data) handler) =>
      (handlers[event] ??= []).add(handler);

  @override
  void emitWithAck(String event, Object data, void Function(dynamic) ack) {
    emits.add((event, data as Map));
    acks.add(ack);
  }

  @override
  void connect() {}

  @override
  void dispose() {}

  void server(String event, [Object? data]) {
    if (event == 'connect') _connected = true;
    for (final h in [...?handlers[event]]) {
      h(data);
    }
  }
}

class _FakeEngine implements RealCallEngine {
  final _events = StreamController<RealCallEngineEvent>.broadcast();

  @override
  Stream<RealCallEngineEvent> get events => _events.stream;

  void push(RealCallEngineEvent e) => _events.add(e);

  @override
  Future<void> join({
    required String channel,
    required String token,
    required int uid,
  }) async {}

  @override
  Future<void> leave() async {}

  @override
  Future<void> setMuted(bool muted) async {}

  @override
  Future<void> switchCamera() async {}
  @override
  Future<void> setVideoEnabled(bool enabled) async {}

  @override
  Future<void> joinAsViewer({
    required String channel,
    required String token,
    required int uid,
  }) async {}

  @override
  Future<void> leaveViewer() async {}

  @override
  Future<void> setRemoteAudioMuted(bool muted) async {}

  @override
  Widget localView() => const SizedBox();

  @override
  Widget remoteView(int uid) => const SizedBox();

  @override
  Future<void> dispose() async {}
}

class _GrantedPermissions extends PermissionService {
  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      PermissionResult.granted;

  @override
  Future<PermissionResult> request(AppPermission permission) async =>
      PermissionResult.granted;
}

class _DeniedPermissions extends PermissionService {
  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      PermissionResult.permanentlyDenied;

  @override
  Future<PermissionResult> request(AppPermission permission) async =>
      PermissionResult.permanentlyDenied;
}

class _FakeDirectPlayer implements DirectVideoPlayer {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> setLooping(bool looping) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}

  @override
  bool get hasError => false;

  @override
  String? get errorDescription => null;

  @override
  double get volume => 1.0;

  @override
  bool get isPlaying => true;

  @override
  Widget buildView() => const ColoredBox(color: Colors.black);

  @override
  Future<void> dispose() async {}
}

void main() {
  test('DiscoverRepository.getCallEmojis parses and sorts by sortOrder', () async {
    final api = _FakeApi();
    final repo = DiscoverRepository(apiService: api);
    final list = await repo.getCallEmojis();
    expect(api.getPaths, ['/api/calls/emojis']);
    expect(list, [
      const CallEmoji(id: 'e1', emoji: '❤️', label: 'Love', sortOrder: 1),
      const CallEmoji(id: 'e2', emoji: '🔥', label: 'Fire', sortOrder: 2),
    ]);
  });

  group('Video call live emojis', () {
    late _FakeApi api;
    late _FakeTransport transport;
    late _FakeEngine engine;
    late ChatSocketService socket;
    late SharedPreferences prefs;
    late TokenManager tokens;
    late DiscoverRepository discoverRepo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: false);
      api = _FakeApi();
      transport = _FakeTransport();
      engine = _FakeEngine();
      socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      socket.connect();
      transport.server('connect');
      discoverRepo = DiscoverRepository(apiService: api, socket: socket);
    });

    tearDown(() async {
      socket.dispose();
    });

    testWidgets(
      'RealCall hides emoji button when list is empty',
      (tester) async {
        api.emojisPayload = const [];
        final bloc = RealCallBloc(
          repository: RealCallRepository(socket: socket, tokenManager: tokens),
          engine: engine,
          permissions: _GrantedPermissions(),
        );
        addTearDown(bloc.close);

        await tester.pumpWidget(
          RepositoryProvider.value(
            value: discoverRepo,
            child: BlocProvider.value(
              value: bloc,
              child: MaterialApp(home: RealCallScreen(engine: engine)),
            ),
          ),
        );

        bloc.add(const RealCallRequested(_partner));
        await tester.pump();
        await tester.pump();
        transport.acks.single({
          'call': {'_id': 'call1'},
          'channel': 'call1',
          'token': 'tok',
        });
        await tester.pump();
        transport.server('call:accepted', {'callId': 'call1', 'channel': 'call1'});
        await tester.pump();
        engine.push(const RealCallJoined());
        await tester.pump();
        await tester.pump();
        transport.acks.last(<String, dynamic>{});
        await tester.pump();

        expect(find.byKey(const ValueKey('real-call-emoji')), findsNothing);
        bloc.add(const RealCallEndPressed());
        await tester.pump();
        transport.acks.last({'call': {}});
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'RealCall opens emoji bar, sends call:emoji with throttle, floats own + partner reactions without duplicating user echo',
      (tester) async {
        final bloc = RealCallBloc(
          repository: RealCallRepository(socket: socket, tokenManager: tokens),
          engine: engine,
          permissions: _GrantedPermissions(),
        );
        addTearDown(bloc.close);

        await tester.pumpWidget(
          RepositoryProvider.value(
            value: discoverRepo,
            child: BlocProvider.value(
              value: bloc,
              child: MaterialApp(home: RealCallScreen(engine: engine)),
            ),
          ),
        );

        bloc.add(const RealCallRequested(_partner));
        await tester.pump();
        await tester.pump();
        transport.acks.single({
          'call': {'_id': 'call1'},
          'channel': 'call1',
          'token': 'tok',
        });
        await tester.pump();
        transport.server('call:accepted', {'callId': 'call1', 'channel': 'call1'});
        await tester.pump();
        engine.push(const RealCallJoined());
        await tester.pump();
        await tester.pump();
        transport.acks.last(<String, dynamic>{});
        await tester.pump();

        expect(find.byKey(const ValueKey('real-call-emoji')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('real-call-emoji')));
        await tester.pump();
        expect(find.byKey(const ValueKey('call-emoji-picker')), findsOneWidget);

        // Tap Love emoji (e1): emits call:emoji and floats ❤️ optimistically.
        await tester.tap(find.byKey(const ValueKey('call-emoji-item-e1')));
        await tester.pump();
        expect(
          transport.emits.where((e) => e.$1 == 'call:emoji').single.$2,
          {'callId': 'call1', 'emojiId': 'e1', 'emoji': '❤️'},
        );
        expect(bloc.state.emojiNotice, 1);
        expect(find.text('❤️'), findsWidgets);

        // Immediate second tap within 300ms is throttled cleanly.
        await tester.tap(find.byKey(const ValueKey('call-emoji-item-e2')));
        await tester.pump();
        expect(transport.emits.where((e) => e.$1 == 'call:emoji'), hasLength(1));

        // Ack returns "Slow down": ignored gracefully without ending call.
        transport.acks.last({'error': 'Slow down'});
        await tester.pump();
        expect(bloc.state.status, RealCallStatus.active);

        // Own server echo (senderRole: user, senderId: a1b2c3d4) does NOT duplicate notice.
        transport.server('call:emoji', {
          'callId': 'call1',
          'emojiId': 'e1',
          'emoji': '❤️',
          'senderRole': 'user',
          'senderId': 'a1b2c3d4',
        });
        await tester.pump();
        expect(bloc.state.emojiNotice, 1);

        // Partner sends 🔥 (senderRole: partner): user sees 🔥 floating immediately.
        transport.server('call:emoji', {
          'callId': 'call1',
          'emojiId': 'e2',
          'emoji': '🔥',
          'senderRole': 'partner',
          'senderId': 'p1',
        });
        await tester.pump();
        await tester.pump();
        expect(bloc.state.emojiNotice, 2);
        expect(bloc.state.lastEmoji, '🔥');
        expect(bloc.state.lastEmojiFromPartner, isTrue);
        expect(find.text('🔥'), findsWidgets);

        // Clean up active floating animations before unmount.
        await tester.pump(const Duration(seconds: 5));
        bloc.add(const RealCallEndPressed());
        await tester.pump();
        transport.acks.last({'call': {}});
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'Fake/Direct VideoCallScreen shows emoji picker, floats reaction, and emits call:emoji',
      (tester) async {
        await tester.pumpWidget(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider.value(
                value: PermissionRepository(
                  service: _DeniedPermissions(),
                  prefs: prefs,
                ),
              ),
              RepositoryProvider.value(value: tokens),
              RepositoryProvider.value(value: discoverRepo),
              RepositoryProvider.value(
                value: RealCallRepository(socket: socket, tokenManager: tokens),
              ),
            ],
            child: MaterialApp(
              home: VideoCallScreen(
                profile: const ProfileModel(id: 'p2', name: 'Aanya'),
                initialToken: const CallToken(
                  callId: 'fake_call_1',
                  channel: 'ch_fake_1',
                  token: 'tok',
                  isDirectVideo: true,
                  videoUrl: 'https://cdn.test/a.mp4',
                ),
                agoraEngine: engine,
                directVideoPlayerFactory: (_) => _FakeDirectPlayer(),
                onEnd: () {},
                onPlaybackStarted: () {},
                onPlaybackFailed: () {},
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('call-emoji')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('call-emoji')));
        await tester.pump();
        expect(find.byKey(const ValueKey('call-emoji-picker')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('call-emoji-item-e1')));
        await tester.pump();

        expect(
          transport.emits.where((e) => e.$1 == 'call:emoji').single.$2,
          {'callId': 'fake_call_1', 'emojiId': 'e1', 'emoji': '❤️'},
        );
        transport.acks.last({'ok': true});
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
