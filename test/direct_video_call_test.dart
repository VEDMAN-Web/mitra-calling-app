import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/media/microphone_service.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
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
import 'package:mitra_user_app/features/real_call/bloc/real_call_bloc.dart';
import 'package:mitra_user_app/features/video_call/view/video_call_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_video_platform.dart';

const _partner = ProfileModel(id: 'p1', name: 'Meera', isReal: false);

class _FakeApi extends Fake implements ApiService {
  final List<String> requests = [];
  Object? tokenError;
  Map<String, dynamic> tokenResponse = {
    'callId': 'call_direct_1',
    'channel': 'chan_direct_1',
    'token': 'rtc_tok_1',
    'uid': 12345,
    'publisherUid': 999999,
    'videoUrl': 'https://res.cloudinary.com/demo/video/upload/sample.mp4',
    'isDirectVideo': true,
    'allVideosWatched': false,
    'remainingVideos': 2,
  };

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    requests.add(path);
    if (path == '/api/calls/agora-token') {
      if (tokenError != null) throw tokenError!;
      return ApiResponse(statusCode: 200, data: tokenResponse);
    }
    if (path == '/api/calls/check-eligibility') {
      return const ApiResponse(
        statusCode: 200,
        data: {'hasEnoughDiamonds': true},
      );
    }
    return const ApiResponse(statusCode: 200, data: {'success': true});
  }
}

class _FakeTransport implements ChatSocketTransport {
  final Map<String, List<void Function(dynamic)>> handlers = {};
  final List<(String, Object)> emits = [];
  final List<void Function(dynamic)> acks = [];
  bool _connected = false;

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

class _FakeDirectEngine implements RealCallEngine, DirectVideoCallEngine {
  final List<String> log = [];
  final _events = StreamController<RealCallEngineEvent>.broadcast();

  @override
  Stream<RealCallEngineEvent> get events => _events.stream;

  void push(RealCallEngineEvent e) => _events.add(e);

  @override
  Future<void> joinDirectVideo({
    required String channel,
    required String token,
    required int uid,
  }) async => log.add('joinDirectVideo $channel $token $uid');

  @override
  Future<void> join({
    required String channel,
    required String token,
    required int uid,
  }) async => log.add('join $channel $token $uid');

  @override
  Future<void> leave() async => log.add('leave');

  @override
  Future<void> joinAsViewer({
    required String channel,
    required String token,
    required int uid,
  }) async => log.add('joinAsViewer $channel $token $uid');

  @override
  Future<void> leaveViewer() async => log.add('leaveViewer');

  @override
  Future<void> setRemoteAudioMuted(bool muted) async =>
      log.add('remoteAudioMuted=$muted');

  @override
  Future<void> setMuted(bool muted) async => log.add('muted=$muted');

  @override
  Future<void> switchCamera() async {}
  @override
  Future<void> setVideoEnabled(bool enabled) async {}

  @override
  Widget localView() => const SizedBox();

  @override
  Widget remoteView(int uid) => const SizedBox();

  @override
  Future<void> dispose() async => _events.close();
}

class _FakeDirectVideoPlayer implements DirectVideoPlayer {
  _FakeDirectVideoPlayer(this.url, {this.failInit = false});

  final String url;
  final bool failInit;
  final List<String> log = [];
  final List<VoidCallback> _listeners = [];
  bool _hasError = false;
  String? _errorDescription;
  double _volume = 1.0;
  bool _isPlaying = false;

  @override
  bool get hasError => _hasError;

  @override
  String? get errorDescription => _errorDescription;

  @override
  double get volume => _volume;

  @override
  bool get isPlaying => _isPlaying;

  void triggerRuntimeError([String msg = 'network lost']) {
    _hasError = true;
    _errorDescription = msg;
    for (final l in [..._listeners]) {
      l();
    }
  }

  @override
  Future<void> initialize() async {
    log.add('init');
    if (failInit) throw Exception('codec init failed');
  }

  @override
  Future<void> play() async {
    _isPlaying = true;
    log.add('play');
  }

  @override
  Future<void> pause() async {
    _isPlaying = false;
    log.add('pause');
  }

  @override
  Future<void> setLooping(bool looping) async => log.add('loop=$looping');

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume;
    log.add('vol=$volume');
  }

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);

  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  @override
  Widget buildView() => const SizedBox(key: ValueKey('fake-video-surface'));

  @override
  Future<void> dispose() async => log.add('dispose');
}

class _DeniedPermissions extends PermissionService {
  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      PermissionResult.permanentlyDenied;

  @override
  Future<PermissionResult> request(AppPermission permission) async =>
      PermissionResult.permanentlyDenied;
}

class _GrantedPermissions extends PermissionService {
  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      PermissionResult.granted;

  @override
  Future<PermissionResult> request(AppPermission permission) async =>
      PermissionResult.granted;
}

class _FakeMic extends MicrophoneService {
  @override
  Future<bool> start() async => false;

  @override
  Future<void> stop() async {}
}

void main() {
  group('CallToken Direct Video contract', () {
    test('parses videoUrl, isDirectVideo, remainingVideos and usesDirectVideo', () {
      final token = CallToken.fromJson({
        'channel': 'ch_1',
        'token': 'tok_1',
        'uid': 42,
        'publisherUid': 999999,
        'videoUrl': 'https://res.cloudinary.com/demo/video/upload/v1/a.mp4',
        'isDirectVideo': true,
        'callId': 'call_1',
        'allVideosWatched': true,
        'remainingVideos': 0,
      });

      expect(token.channel, 'ch_1');
      expect(token.token, 'tok_1');
      expect(token.uid, 42);
      expect(token.publisherUid, 999999);
      expect(
        token.videoUrl,
        'https://res.cloudinary.com/demo/video/upload/v1/a.mp4',
      );
      expect(token.isDirectVideo, isTrue);
      expect(token.usesDirectVideo, isTrue);
      expect(token.callId, 'call_1');
      expect(token.allVideosWatched, isTrue);
      expect(token.remainingVideos, 0);
    });

    test('legacy token without videoUrl or isDirectVideo has usesDirectVideo=false', () {
      final legacy = CallToken.fromJson({
        'channel': 'ch_1',
        'token': 'tok_1',
        'publisherUid': 999999,
      });
      expect(legacy.isDirectVideo, isFalse);
      expect(legacy.videoUrl, isNull);
      expect(legacy.usesDirectVideo, isFalse);
    });
  });

  group('Direct Video + Background Agora in VideoCallScreen', () {
    late _FakeApi api;
    late _FakeTransport transport;
    late ChatSocketService socket;
    late _FakeDirectEngine engine;
    late _FakeDirectVideoPlayer player;
    late List<String> events;
    late List<(String, int)> serverEnded;
    late List<int> balances;
    late List<String> errorMessages;

    Future<void> pumpDirectScreen(
      WidgetTester tester, {
      bool failInit = false,
      CallToken? initialToken,
      bool realPlayer = false,
      CallerRole initiatedBy = CallerRole.user,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      await tokens.saveSession(
        token: 'jwt',
        userId: 'a1b2c3d4',
        isGuest: true,
      );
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
                service: _DeniedPermissions(),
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
              profile: _partner,
              initialToken: initialToken,
              initiatedBy: initiatedBy,
              microphone: _FakeMic(),
              directVideoPlayerFactory: realPlayer
                  ? null
                  : (url) {
                      player = _FakeDirectVideoPlayer(url, failInit: failInit);
                      return player;
                    },
              onEnd: () => events.add('end'),
              onServerEnded: (r, s) => serverEnded.add((r, s)),
              onDiamondBalanceUpdated: balances.add,
              onInsufficientDiamonds: () => events.add('insufficient'),
              onPlaybackError: errorMessages.add,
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
      api = _FakeApi();
      transport = _FakeTransport();
      engine = _FakeDirectEngine();
      events = [];
      serverEnded = [];
      balances = [];
      errorMessages = [];
    });

    testWidgets(
      'the video goes on by itself when joining Agora or a sound stops it',
      (tester) async {
        final platform = FakeVideoPlatform.install();
        await pumpDirectScreen(tester, realPlayer: true);
        await tester.pump(const Duration(milliseconds: 200));
        expect(events, ['started']);
        expect(platform.plays, 1);

        for (var n = 2; n <= 3; n++) {
          platform.stopFromOutside();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(platform.plays, n);
        }

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        expect(platform.plays, 3, reason: 'not after the call');
      },
    );

    testWidgets('an automatic call says it is a video message', (tester) async {
      await pumpDirectScreen(tester, initiatedBy: CallerRole.partner);
      expect(find.text('Video message daily'), findsOneWidget);
    });

    testWidgets(
      'plays videoUrl immediately without waiting for publisherUid, joins Agora in background, emits call:joined, and toggles speaker volume',
      (tester) async {
        await pumpDirectScreen(tester);

        // Video player started & Agora joined in background concurrently.
        expect(player.url, 'https://res.cloudinary.com/demo/video/upload/sample.mp4');
        expect(player.log, ['init', 'loop=true', 'vol=1.0', 'play']);
        expect(engine.log, ['joinDirectVideo chan_direct_1 rtc_tok_1 12345']);
        expect(events, ['started']);
        expect(
          find.byKey(const ValueKey('video-call-partner-direct-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('video-call-partner-agora-view')),
          findsNothing,
        );

        // Waiting 25s without onUserJoined(999999) does NOT fail the call.
        await tester.pump(const Duration(seconds: 25));
        expect(events, ['started']);

        // Agora join fires -> emits call:joined and preserves video_player vol=1.0.
        engine.push(const RealCallJoined());
        await tester.pump();
        expect(player.volume, 1.0);
        expect(transport.emits.length, 1);
        expect(transport.emits.single.$1, 'call:joined');
        expect(transport.emits.single.$2, {'callId': 'call_direct_1'});
        transport.acks.last(<String, dynamic>{});

        // Legacy remote publisher events are ignored in direct video mode.
        engine.push(const RealCallRemoteJoined(999999));
        engine.push(const RealCallRemoteLeft(999999));
        await tester.pump();
        expect(events, ['started']);
        expect(
          find.byKey(const ValueKey('video-call-partner-agora-view')),
          findsNothing,
        );

        // Server diamond deduction event updates callback.
        transport.server('call:diamonds_deducted', {
          'callId': 'call_direct_1',
          'diamondsCharged': 60,
          'diamondBalance': 140,
        });
        await tester.pump();
        expect(balances, [140]);

        // Hangup stops & disposes video player, emits call:end, and leaves Agora on dispose.
        await tester.tap(find.byKey(const ValueKey('call-end')));
        await tester.pump();
        expect(events, ['started', 'end']);
        expect(player.log.sublist(player.log.length - 2), ['pause', 'dispose']);
        expect(transport.emits.last.$1, 'call:end');
        expect(transport.emits.last.$2, {'callId': 'call_direct_1'});
        transport.acks.last(<String, dynamic>{});
        await tester.pumpWidget(const SizedBox());
        expect(engine.log.last, 'leaveViewer');
      },
    );

    testWidgets('call:ended stops/disposes direct video and leaves Agora cleanly', (
      tester,
    ) async {
      await pumpDirectScreen(tester);
      engine.push(const RealCallJoined());
      await tester.pump();
      transport.acks.last(<String, dynamic>{});

      transport.server('call:ended', {
        'callId': 'call_direct_1',
        'reason': 'max_duration',
        'durationSeconds': 60,
      });
      await tester.pump();

      expect(serverEnded, [('max_duration', 60)]);
      expect(player.log.sublist(player.log.length - 2), ['pause', 'dispose']);
      expect(engine.log.last, 'leaveViewer');
      // Only call:joined was emitted; no duplicate call:end after server ended.
      expect(transport.emits.map((e) => e.$1).toList(), ['call:joined']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('videoUrl runtime error ends call cleanly so billing stops', (
      tester,
    ) async {
      await pumpDirectScreen(tester);
      engine.push(const RealCallJoined());
      await tester.pump();
      transport.acks.last(<String, dynamic>{});

      player.triggerRuntimeError('404 media');
      await tester.pump();

      expect(events, ['started', 'end']);
      expect(player.log.sublist(player.log.length - 2), ['pause', 'dispose']);
      expect(engine.log.last, 'leaveViewer');
      expect(transport.emits.last.$1, 'call:end');
      transport.acks.last(<String, dynamic>{});
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('402 insufficient diamonds triggers onInsufficientDiamonds', (
      tester,
    ) async {
      api.tokenError = const ApiException('Insufficient diamonds', statusCode: 402);
      await pumpDirectScreen(tester);
      expect(events, ['insufficient']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('403/409 forwards server error message to onPlaybackError', (
      tester,
    ) async {
      api.tokenError = const ApiException('Already in an active call', statusCode: 409);
      await pumpDirectScreen(tester);
      expect(errorMessages, ['Already in an active call']);
      expect(events, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('call:start ack with isReal=false + ring cancel', () {
    test('fake partner ring cancelled by user emits call:end and does NOT call agora-token', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: true);
      final transport = _FakeTransport();
      final socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      addTearDown(socket.dispose);
      socket.connect();
      transport.server('connect');
      final api = _FakeApi();
      final discover = DiscoverVideoCallBloc(
        repository: DiscoverRepository(apiService: api),
        freeCall: FreeCallRepository(prefs: prefs),
      );
      final engine = _FakeDirectEngine();
      final real = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _GrantedPermissions(),
      );
      addTearDown(() async {
        await real.close();
        await discover.close();
        await engine.dispose();
      });

      real.add(const RealCallRequested(_partner));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(transport.emits.single.$1, 'call:start');
      transport.acks.single({
        'call': {'_id': 'fakeCallId'},
        'isReal': false,
      });
      await Future<void>.delayed(Duration.zero);
      expect(real.state.status, RealCallStatus.ringing);

      // Hang up during ring before agora-token is called.
      real.add(const RealCallEndPressed());
      await Future<void>.delayed(Duration.zero);
      expect(transport.emits.last.$1, 'call:end');
      expect(transport.emits.last.$2, {'callId': 'fakeCallId'});
      transport.acks.last({'call': {}});
      await Future<void>.delayed(Duration.zero);
      expect(real.state.status, RealCallStatus.idle);
      expect(api.requests, isEmpty);
    });

    test('RealCallCancelSilently during ringing does NOT call engine.leave()', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: true);
      final transport = _FakeTransport();
      final socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      addTearDown(socket.dispose);
      socket.connect();
      transport.server('connect');
      final engine = _FakeDirectEngine();
      final real = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _GrantedPermissions(),
      );
      addTearDown(() async {
        await real.close();
        await engine.dispose();
      });

      real.add(const RealCallRequested(_partner));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      transport.acks.single({
        'call': {'_id': 'c1'},
        'channel': 'c1',
        'token': 'tok1',
      });
      await Future<void>.delayed(Duration.zero);
      expect(real.state.status, RealCallStatus.ringing);

      // Simulate fallback starting Agora joinDirectVideo before CancelSilently arrives.
      await engine.joinDirectVideo(channel: 'c2', token: 'tok2', uid: 99);
      real.add(const RealCallCancelSilently());
      await Future<void>.delayed(Duration.zero);
      expect(real.state.status, RealCallStatus.idle);
      expect(engine.log, ['joinDirectVideo c2 tok2 99']);
    });

    test('RealCallJoined re-applies muted=true if user muted while connecting', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'jwt', userId: 'a1b2c3d4', isGuest: true);
      final transport = _FakeTransport();
      final socket = ChatSocketService(
        tokenManager: tokens,
        transportFactory: (_, _) => transport,
      );
      addTearDown(socket.dispose);
      socket.connect();
      transport.server('connect');
      final engine = _FakeDirectEngine();
      final real = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: _GrantedPermissions(),
      );
      addTearDown(() async {
        await real.close();
        await engine.dispose();
      });

      real.add(const RealCallRequested(_partner));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      transport.acks.single({
        'call': {'_id': 'c1'},
        'channel': 'c1',
        'token': 'tok1',
      });
      await Future<void>.delayed(Duration.zero);
      transport.server('call:accepted', {'callId': 'c1', 'channel': 'c1'});
      await Future<void>.delayed(Duration.zero);

      real.add(const RealCallMuteToggled());
      await Future<void>.delayed(Duration.zero);
      engine.push(const RealCallJoined());
      await Future<void>.delayed(Duration.zero);

      expect(real.state.status, RealCallStatus.active);
      expect(real.state.isMuted, isTrue);
      expect(engine.log.where((e) => e == 'muted=true').length, 2);
    });
  });

  group('Fake video call original audio routing & multi-URL playback', () {
    testWidgets(
      'multiple video URLs play with audio enabled (vol=1.0), skip remote Agora mute on DirectVideoCallEngine, and stop/mute audio on end',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final tokens = TokenManager(prefs);
        await tokens.saveSession(
          token: 'jwt',
          userId: 'a1b2c3d4',
          isGuest: true,
        );

        for (final url in [
          'https://cdn.example.com/fake_video_1.mp4',
          'https://cdn.example.com/fake_video_2.mp4',
        ]) {
          final api = _FakeApi()
            ..tokenResponse = {
              'callId': 'call_audio_1',
              'channel': 'chan_audio_1',
              'token': 'rtc_tok_1',
              'uid': 12345,
              'publisherUid': 999999,
              'videoUrl': url,
              'isDirectVideo': true,
            };
          final transport = _FakeTransport();
          final engine = _FakeDirectEngine();
          final socket = ChatSocketService(
            tokenManager: tokens,
            transportFactory: (_, _) => transport,
          );
          socket.connect();
          transport.server('connect');
          late _FakeDirectVideoPlayer player;
          final events = <String>[];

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
                RepositoryProvider.value(
                  value: DiscoverRepository(apiService: api),
                ),
                RepositoryProvider.value(
                  value: RealCallRepository(
                    socket: socket,
                    tokenManager: tokens,
                  ),
                ),
                RepositoryProvider<RealCallEngine>.value(value: engine),
              ],
              child: MaterialApp(
                home: VideoCallScreen(
                  profile: _partner,
                  microphone: _FakeMic(),
                  directVideoPlayerFactory: (videoUrl) {
                    player = _FakeDirectVideoPlayer(videoUrl);
                    return player;
                  },
                  onEnd: () => events.add('end'),
                  onPlaybackStarted: () => events.add('started'),
                  onPlaybackFailed: () => events.add('failed'),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump();

          expect(player.url, url);
          expect(player.isPlaying, isTrue);
          expect(player.volume, 1.0);

          engine.push(const RealCallJoined());
          await tester.pump();
          transport.acks.last(<String, dynamic>{});

          // Must never invoke Agora remote audio mute on DirectVideoCallEngine.
          expect(
            engine.log.any((e) => e.startsWith('remoteAudioMuted')),
            isFalse,
          );
          expect(player.volume, 1.0);

          // Advance past the 800ms end guard, tap End Call, and verify stop/mute.
          await tester.pump(const Duration(seconds: 1));
          await tester.tap(find.byKey(const ValueKey('call-end')));
          await tester.pump();
          transport.acks.last(<String, dynamic>{});

          expect(events, ['started', 'end']);
          expect(
            player.log.sublist(player.log.length - 3),
            ['vol=0.0', 'pause', 'dispose'],
          );
          expect(player.isPlaying, isFalse);

          await tester.pumpWidget(const SizedBox());
          socket.dispose();
          await engine.dispose();
        }
      },
    );
  });
}
