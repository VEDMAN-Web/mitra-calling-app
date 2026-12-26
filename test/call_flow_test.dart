import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/media/microphone_service.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/data/models/call_token.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/free_call_repository.dart';
import 'package:mitra_user_app/data/repositories/permission_repository.dart';
import 'package:mitra_user_app/data/repositories/real_call_repository.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_video_call_bloc.dart';
import 'package:mitra_user_app/features/discover/view/partner_busy_dialog.dart';
import 'package:mitra_user_app/features/discover/view/partner_offline_dialog.dart';
import 'package:mitra_user_app/features/real_call/bloc/real_call_bloc.dart';
import 'package:mitra_user_app/features/video_call/view/video_call_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';


const _fake = ProfileModel(id: 'p1', name: 'Meera');
const _onCall = ProfileModel(
  id: 'p1',
  name: 'Meera',
  isReal: true,
  isOnCall: true,
);
const _free = ProfileModel(id: 'p1', name: 'Meera', isReal: true);

/// The server behind the real [DiscoverRepository].
class _Api extends Fake implements ApiService {
  final List<String> requests = [];
  final List<Object?> tokenBodies = [];
  final List<Object?> stopBodies = [];
  final List<Object?> watchedBodies = [];
  bool allVideosWatched = false;
  int? intervalSeconds;

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    requests.add('POST $path');
    if (path.endsWith('/agora-publisher/stop')) stopBodies.add(data);
    if (path == '/api/calls/agora-token') {
      tokenBodies.add(data);
      return ApiResponse(
        statusCode: 200,
        data: {
          'callId': 'call7',
          'channel': 'fallback1',
          'token': 'viewer-token',
          'uid': 5,
          'publisherUid': 7,
          'allVideosWatched': allVideosWatched,
          if (intervalSeconds != null) 'intervalSeconds': intervalSeconds,
        },
      );
    }
    if (path.endsWith('/check-eligibility')) {
      return const ApiResponse(
        statusCode: 200,
        data: {'hasEnoughDiamonds': true},
      );
    }
    return const ApiResponse(statusCode: 200, data: {'success': true});
  }
}

class _Transport implements ChatSocketTransport {
  final Map<String, List<void Function(dynamic)>> handlers = {};
  final List<String> emits = [];
  final List<Map<dynamic, dynamic>> emitPayloads = [];
  final List<void Function(dynamic)> acks = [];
  bool _connected = false;

  @override
  bool get connected => _connected;

  @override
  void on(String event, void Function(dynamic data) handler) =>
      (handlers[event] ??= []).add(handler);

  @override
  void emitWithAck(String event, Object data, void Function(dynamic) ack) {
    emits.add(event);
    emitPayloads.add(data as Map);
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

class _Engine implements RealCallEngine {
  final List<String> log = [];

  final _events = StreamController<RealCallEngineEvent>.broadcast();

  @override
  Stream<RealCallEngineEvent> get events => _events.stream;

  void push(RealCallEngineEvent e) => _events.add(e);

  @override
  Future<void> join({
    required String channel,
    required String token,
    required int uid,
  }) async => log.add('join');

  @override
  Future<void> leave() async => log.add('leave');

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
  }) async => log.add('view $channel $token $uid');

  @override
  Future<void> leaveViewer() async => log.add('leaveViewer');

  @override
  Future<void> setRemoteAudioMuted(bool muted) async =>
      log.add('remoteMuted=$muted');

  @override
  Widget localView() => const SizedBox();

  @override
  Widget remoteView(int uid) => const SizedBox();

  @override
  Future<void> dispose() async {}
}

class _Permissions extends PermissionService {
  _Permissions(this.result);

  final PermissionResult result;

  @override
  Future<PermissionResult> status(AppPermission permission) async => result;

  @override
  Future<PermissionResult> request(AppPermission permission) async => result;
}

class _Mic extends MicrophoneService {
  @override
  Future<bool> start() async => false;

  @override
  Future<void> stop() async {}
}

Future<void> _settle() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<DiscoverVideoCallBloc> _discover(_Api api) async {
  SharedPreferences.setMockInitialValues({});
  return DiscoverVideoCallBloc(
    repository: DiscoverRepository(apiService: api),
    freeCall: FreeCallRepository(prefs: await SharedPreferences.getInstance()),
  );
}

void main() {
  late _Api api;
  setUp(() => api = _Api());

  group('real and fake partners both go through check-eligibility + call:start', () {
    for (final (name, profile) in [
      ('isReal false', _fake),
      ('isReal true, isOnCall true', _onCall),
    ]) {
      test('$name: calls check-eligibility then starts realCall, ignoring double taps', () async {
        final bloc = await _discover(api);
        bloc
          ..add(DiscoverVideoCallRequested(profile))
          ..add(DiscoverVideoCallRequested(profile));
        await _settle();
        expect(api.requests, ['POST /api/calls/check-eligibility']);
        expect(bloc.state.realCall, profile);
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.connectionErrorNotice, 0);
        await bloc.close();
      });
    }
  });

  group('real and free: Agora, fallback after no answer', () {
    const timeout = Duration(milliseconds: 500);
    const pastTimeout = Duration(milliseconds: 800);

    late _Transport transport;
    late _Engine engine;
    late ChatSocketService socket;
    late DiscoverVideoCallBloc discover;
    late RealCallBloc real;
    late List<StreamSubscription<Object?>> wiring;
    var otherCall = false;

    /// Both blocs, connected the way Home connects them.
    setUp(() async {
      discover = await _discover(api);
      final tokens = TokenManager(await SharedPreferences.getInstance());
      await tokens.saveSession(token: 'jwt', userId: '6b0e9809f4645b4a7d3ae166', isGuest: true);
      transport = _Transport();
      engine = _Engine();
      otherCall = false;
      socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      real = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _Permissions(PermissionResult.granted),
        noAnswerTimeout: timeout,
        isOtherCallActive: () => otherCall,
      );
      var previous = discover.state;
      var previousReal = real.state;
      wiring = [
        discover.stream.listen((s) {
          if (s.realCall != previous.realCall && s.realCall != null) {
            real.add(RealCallRequested(s.realCall!));
          }
          if (s.cancelRealCallNotice != previous.cancelRealCallNotice) {
            real.add(const RealCallCancelSilently());
          }
          previous = s;
        }),
        real.stream.listen((s) {
          if (s.noAnswerNotice != previousReal.noAnswerNotice &&
              s.noAnswerNotice != 0) {
            discover.add(DiscoverVideoCallFallbackRequested(s.profile!));
          }
          if (s.profile != previousReal.profile && s.profile == null) {
            discover.add(
              DiscoverRealCallFinished(wasActive: s.lastCallWasActive),
            );
          }
          previousReal = s;
        }),
      ];
      socket.connect();
      transport.server('connect');
    });

    tearDown(() async {
      for (final s in wiring) {
        await s.cancel();
      }
      await real.close();
      await discover.close();
      socket.dispose();
    });

    Future<void> ring() async {
      discover.add(const DiscoverVideoCallRequested(_free));
      await _settle();
      transport.acks.last({
        'call': {'_id': 'call1'},
        'channel': 'call1',
        'token': 'agora-token',
      });
      await _settle();
      expect(real.state.status, RealCallStatus.ringing);
    }

    Future<void> noAnswer() async {
      await Future<void>.delayed(pastTimeout);
      await _settle();
    }

    void accept() => transport.server('call:accepted', {
      'callId': 'call1',
      'channel': 'call1',
    });

    test('accepted in time: Agora, no agora-token request', () async {
      await ring();
      accept();
      await noAnswer();
      expect(engine.log, ['join']);
      expect(api.requests, ['POST /api/calls/check-eligibility']);
      expect(discover.state.videoCall, isNull);
    });

    test('Case 4: call:missed calls agora-token immediately and opens video call', () async {
      await ring();
      transport.server('call:missed', {'callId': 'call1'});
      await _settle();
      expect(api.requests, [
        'POST /api/calls/check-eligibility',
        'POST /api/calls/agora-token',
      ]);
      expect(api.tokenBodies, [
        {'partnerId': 'p1', 'initiatedBy': 'user'},
      ]);
      expect(transport.emits, ['call:start']);
      expect(real.state.status, RealCallStatus.idle);
      expect(real.state.endNotice, 0);
      expect(discover.state.videoCall, _free);
      expect(discover.state.videoCallToken?.callId, 'call7');
      expect(discover.state.realCall, isNull);
      expect(discover.state.continuePrompt, isNull);
    });

    for (final event in [
      'call:accepted',
      'call:declined',
      'call:missed',
      'call:ended',
    ]) {
      test('$event after fallback decided is ignored', () async {
        await ring();
        await noAnswer();
        transport.server(event, {'callId': 'call1', 'channel': 'call1'});
        await _settle();
        expect(real.state.status, RealCallStatus.idle);
        expect(engine.log, isNot(contains('join')));
        expect(discover.state.videoCall, _free);
        expect(api.requests, [
          'POST /api/calls/check-eligibility',
          'POST /api/calls/agora-token',
        ]);
      });
    }

    test('Case 2: call:declined closes calling screen with busyDialogNotice, no video flow', () async {
      await ring();
      transport.server('call:declined', {'callId': 'call1'});
      await _settle();
      expect(real.state.status, RealCallStatus.idle);
      expect(real.state.busyDialogNotice, 1);
      expect(discover.state.videoCall, isNull);
      expect(api.requests, ['POST /api/calls/check-eligibility']);
      expect(engine.log, isNot(contains('join')));
    });

    for (final reason in ['hangup', 'connection_lost']) {
      group('partner cuts the ringing call (call:ended $reason)', () {
        Future<void> cut() async {
          await ring();
          final data = {'callId': 'call1', 'reason': reason};
          transport.server('call:ended', data);
          transport.server('call:ended', data);
          // No waiting for the 10 s.
          await _settle();
        }

        test('fallback video call at once and only once', () async {
          await cut();
          expect(api.requests, [
            'POST /api/calls/check-eligibility',
            'POST /api/calls/agora-token',
          ]);
          expect(discover.state.videoCall, _free);
          expect(real.state.status, RealCallStatus.idle);
          expect(real.state.endNotice, 0);
          // The call is already over on the server.
          expect(transport.emits, ['call:start']);
          await noAnswer();
          expect(api.requests, [
            'POST /api/calls/check-eligibility',
            'POST /api/calls/agora-token',
          ]);
          expect(engine.log, isNot(contains('join')));
        });
      });
    }

    for (final (why, event, data) in <(String, String, Map<String, Object>)>[
      (
        'out of diamonds',
        'call:ended',
        {'callId': 'call1', 'reason': 'out_of_diamonds'},
      ),
      ('another call\'s decline', 'call:declined', {'callId': 'other'}),
    ]) {
      test('$why before the 10 s: no immediate fallback', () async {
        await ring();
        transport.server(event, data);
        await _settle();
        expect(api.requests, isNot(contains('POST /api/calls/agora-token')));
      });
    }

    test('the user ending the ringing call: no fallback', () async {
      await ring();
      real.add(const RealCallEndPressed());
      await _settle();
      transport.acks.last({'call': {}});
      await noAnswer();
      expect(api.requests, isNot(contains(contains('/videos'))));
      expect(discover.state.videoCall, isNull);
    });

    test('partner ends an accepted call: no fallback', () async {
      await ring();
      accept();
      await _settle();
      transport.server('call:ended', {'callId': 'call1', 'reason': 'hangup'});
      await noAnswer();
      expect(api.requests, isNot(contains(contains('/videos'))));
      expect(discover.state.videoCall, isNull);
    });

    test('an incoming call during a video call is declined', () async {
      otherCall = true;
      transport.server('call:incoming', {
        'callId': 'call9',
        'channel': 'call9',
        'caller': {'_id': 'p9', 'name': 'Other'},
      });
      await _settle();
      expect(real.state.status, RealCallStatus.idle);
      expect(transport.emits, ['call:respond']);
    });
  });

  group('video call screen stream', () {
    late _Engine engine;
    late _Api api;
    late List<String> events;
    late _Transport transport;
    late ChatSocketService socket;

    Future<void> pumpScreen(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: true);
      socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      addTearDown(socket.dispose);
      socket.connect();
      transport.server('connect');
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(
              value: PermissionRepository(
                service: _Permissions(PermissionResult.permanentlyDenied),
                prefs: prefs,
              ),
            ),
            RepositoryProvider.value(value: tokens),
            RepositoryProvider.value(value: DiscoverRepository(apiService: api)),
            RepositoryProvider.value(
              value: RealCallRepository(socket: socket, tokenManager: tokens),
            ),
            RepositoryProvider<RealCallEngine>.value(value: engine),
          ],
          child: MaterialApp(
            home: VideoCallScreen(
              profile: _fake,
              microphone: _Mic(),
              onEnd: () => events.add('end'),
              onPlaybackStarted: () => events.add('started'),
              onPlaybackFailed: () => events.add('failed'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    setUp(() {
      engine = _Engine();
      api = _Api();
      events = [];
      transport = _Transport();
    });

    testWidgets('started when the publisher joins, ended when it leaves', (
      tester,
    ) async {
      await pumpScreen(tester);
      expect(engine.log, ['view fallback1 viewer-token 5']);
      expect(transport.emits, isEmpty);
      engine.push(const RealCallJoined());
      await tester.pump(const Duration(seconds: 2));
      expect(transport.emits, ['call:joined']);
      transport.acks.last(<String, dynamic>{});
      engine.push(const RealCallRemoteJoined(8));
      await tester.pump();
      expect(events, isEmpty, reason: 'joining, or another uid, is not it');

      engine.push(const RealCallRemoteJoined(7));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(events, ['started']);
      expect(find.text('00:01'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('video-call-partner-agora-view')),
        findsOneWidget,
      );

      engine.push(const RealCallRemoteLeft(7));
      await tester.pump();
      expect(events, ['started', 'end']);
      await tester.pumpWidget(const SizedBox());
      expect(engine.log.last, 'leaveViewer');
      expect(api.requests, [
        'POST /api/calls/agora-token',
        'POST /api/calls/agora-publisher/stop',
      ]);
      expect(api.stopBodies, [
        {'callId': 'call7'},
      ]);
    });

    testWidgets('no publisher in time reports failure only', (tester) async {
      await pumpScreen(tester);
      await tester.pump(const Duration(seconds: 21));
      expect(events, ['failed']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'initialToken skips redundant agora-token call, sends intervalSeconds on call:joined, and handles call:ended',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final tokens = TokenManager(prefs);
        await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: true);
        socket = ChatSocketService(
          tokenManager: tokens,
          transportFactory: (_, _) => transport,
        );
        addTearDown(socket.dispose);
        socket.connect();
        transport.server('connect');

        final serverEndReasons = <(String, int)>[];
        await tester.pumpWidget(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider.value(
                value: PermissionRepository(
                  service: _Permissions(PermissionResult.permanentlyDenied),
                  prefs: prefs,
                ),
              ),
              RepositoryProvider.value(value: tokens),
              RepositoryProvider.value(value: DiscoverRepository(apiService: api)),
              RepositoryProvider.value(
                value: RealCallRepository(socket: socket, tokenManager: tokens),
              ),
              RepositoryProvider<RealCallEngine>.value(value: engine),
            ],
            child: MaterialApp(
              home: VideoCallScreen(
                profile: _fake,
                initialToken: const CallToken(
                  callId: 'call99',
                  channel: 'ch99',
                  token: 'tok99',
                  uid: 55,
                  publisherUid: 77,
                  allVideosWatched: true,
                  intervalSeconds: 10,
                ),
                microphone: _Mic(),
                onEnd: () => events.add('end'),
                onServerEnded: (r, s) => serverEndReasons.add((r, s)),
                onPlaybackStarted: () => events.add('started'),
                onPlaybackFailed: () => events.add('failed'),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(api.requests, isEmpty);
        expect(engine.log, ['view ch99 tok99 55']);
        engine.push(const RealCallJoined());
        await tester.pump();
        expect(transport.emits, ['call:joined']);
        expect(transport.emitPayloads.single, {
          'callId': 'call99',
          'intervalSeconds': 10,
        });
        transport.acks.last(<String, dynamic>{});

        engine.push(const RealCallRemoteJoined(77));
        await tester.pump();
        expect(events, ['started']);

        transport.server('call:ended', {
          'callId': 'call99',
          'reason': 'max_duration',
          'durationSeconds': 60,
        });
        await tester.pump();
        expect(serverEndReasons, [('max_duration', 60)]);
        expect(engine.log.last, 'leaveViewer');
        expect(transport.emits, ['call:joined']);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('user pressing End emits call:end {callId}', (tester) async {
      await pumpScreen(tester);
      engine.push(const RealCallJoined());
      await tester.pump(const Duration(seconds: 1));
      transport.acks.last(<String, dynamic>{});
      engine.push(const RealCallRemoteJoined(7));
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('call-end')));
      await tester.pump();
      expect(events, ['started', 'end']);
      expect(transport.emits, ['call:joined', 'call:end']);
      expect(transport.emitPayloads.last, {'callId': 'call7'});
      transport.acks.last(<String, dynamic>{});
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('59s maxCallDuration shows Continue Call dialog at 59s without disconnecting Agora, and ends on End Call', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: true);
      socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      addTearDown(socket.dispose);
      socket.connect();
      transport.server('connect');

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(
              value: PermissionRepository(
                service: _Permissions(PermissionResult.permanentlyDenied),
                prefs: prefs,
              ),
            ),
            RepositoryProvider.value(value: tokens),
            RepositoryProvider.value(value: DiscoverRepository(apiService: api)),
            RepositoryProvider.value(
              value: RealCallRepository(socket: socket, tokenManager: tokens),
            ),
            RepositoryProvider<RealCallEngine>.value(value: engine),
          ],
          child: MaterialApp(
            home: VideoCallScreen(
              profile: _fake,
              maxCallDuration: const Duration(seconds: 59),
              microphone: _Mic(),
              onEnd: () => events.add('end'),
              onPlaybackStarted: () => events.add('started'),
              onPlaybackFailed: () => events.add('failed'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      engine.push(const RealCallJoined());
      await tester.pump();
      transport.acks.last(<String, dynamic>{});
      engine.push(const RealCallRemoteJoined(7));
      await tester.pump();
      expect(events, ['started']);
      expect(
        find.byKey(const ValueKey('video-call-partner-agora-view')),
        findsOneWidget,
      );

      // Still active at 58 s, no Continue Call dialog yet.
      await tester.pump(const Duration(seconds: 58));
      expect(events, ['started']);
      expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);

      // At 59 s: shows Continue Call dialog, keeps Agora & publisher connected.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);
      expect(events, ['started']);
      expect(
        find.byKey(const ValueKey('video-call-partner-agora-view')),
        findsOneWidget,
      );
      expect(engine.log.contains('leaveViewer'), isFalse);
      expect(transport.emits, ['call:joined']);
      expect(api.stopBodies, isEmpty);

      // Tapping End Call disconnects Agora, calls stopPublisher, emits call:end once.
      await tester.tap(find.byKey(const ValueKey('continue-call-end-button')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);
      expect(events, ['started', 'end']);
      expect(
        find.byKey(const ValueKey('video-call-partner-agora-view')),
        findsNothing,
      );
      expect(engine.log.last, 'leaveViewer');
      expect(transport.emits, ['call:joined', 'call:end']);
      expect(api.stopBodies, [
        {'callId': 'call7'},
      ]);
      transport.acks.last(<String, dynamic>{});

      // Remote leaving afterward does not fire duplicate end events.
      engine.push(const RealCallRemoteLeft(7));
      await tester.pump(const Duration(seconds: 5));
      expect(events, ['started', 'end']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('manual hangup cancels 59s timer so no duplicate end fires', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: true);
      socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      addTearDown(socket.dispose);
      socket.connect();
      transport.server('connect');

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(
              value: PermissionRepository(
                service: _Permissions(PermissionResult.permanentlyDenied),
                prefs: prefs,
              ),
            ),
            RepositoryProvider.value(value: tokens),
            RepositoryProvider.value(value: DiscoverRepository(apiService: api)),
            RepositoryProvider.value(
              value: RealCallRepository(socket: socket, tokenManager: tokens),
            ),
            RepositoryProvider<RealCallEngine>.value(value: engine),
          ],
          child: MaterialApp(
            home: VideoCallScreen(
              profile: _fake,
              maxCallDuration: const Duration(seconds: 59),
              microphone: _Mic(),
              onEnd: () => events.add('end'),
              onPlaybackStarted: () => events.add('started'),
              onPlaybackFailed: () => events.add('failed'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      engine.push(const RealCallJoined());
      await tester.pump(const Duration(seconds: 1));
      transport.acks.last(<String, dynamic>{});
      engine.push(const RealCallRemoteJoined(7));
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('call-end')));
      await tester.pump();
      transport.acks.last(<String, dynamic>{});
      expect(events, ['started', 'end']);

      // Passing 59s must NOT emit another call:end or onEnd.
      await tester.pump(const Duration(seconds: 65));
      expect(events, ['started', 'end']);
      expect(transport.emits, ['call:joined', 'call:end']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('normal manual call shows Continue Call dialog at 59s and ends safely on dialog timeout', (
      tester,
    ) async {
      await pumpScreen(tester);
      engine.push(const RealCallJoined());
      await tester.pump();
      transport.acks.last(<String, dynamic>{});
      engine.push(const RealCallRemoteJoined(7));
      await tester.pump();
      expect(events, ['started']);

      await tester.pump(const Duration(seconds: 58));
      expect(events, ['started']);
      expect(find.byKey(const ValueKey('continue-call-dialog')), findsNothing);

      // At 59 s: Continue Call dialog opens while Agora stays active.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byKey(const ValueKey('continue-call-dialog')), findsOneWidget);
      expect(events, ['started']);
      expect(
        find.byKey(const ValueKey('video-call-partner-agora-view')),
        findsOneWidget,
      );
      expect(engine.log.contains('leaveViewer'), isFalse);

      // Dialog timeout (15 s) safely ends the call.
      await tester.pump(const Duration(seconds: 15));
      await tester.pump();
      expect(events, ['started', 'end']);
      expect(engine.log.last, 'leaveViewer');
      expect(transport.emits, ['call:joined', 'call:end']);
      transport.acks.last(<String, dynamic>{});
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Offline and Busy dialogs', () {
    testWidgets('Partner Offline dialog renders and closes', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showPartnerOfflineDialog(
                  context,
                  partnerName: 'Meera',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('partner-offline-dialog')), findsOneWidget);
      expect(find.text('Partner is Offline'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('partner-offline-ok')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('partner-offline-dialog')), findsNothing);
    });

    testWidgets('Partner Busy dialog renders with no-diamonds badge and closes', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showPartnerBusyDialog(
                  context,
                  partnerName: 'Meera',
                  noDiamondsDeducted: true,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('partner-busy-dialog')), findsOneWidget);
      expect(find.text('Partner is Busy'), findsOneWidget);
      expect(find.text('No diamonds were deducted'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('partner-busy-ok')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('partner-busy-dialog')), findsNothing);
    });
  });
}
