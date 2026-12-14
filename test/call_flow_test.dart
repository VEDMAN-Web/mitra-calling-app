import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/config/startup_popups.dart';
import 'package:mitra_user_app/core/media/microphone_service.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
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

const _url = 'https://cdn.test/a.mp4';
const _fake = ProfileModel(id: 'p1', name: 'Meera');
const _onCall = ProfileModel(
  id: 'p1',
  name: 'Meera',
  isReal: true,
  isOnCall: true,
);
const _free = ProfileModel(id: 'p1', name: 'Meera', isReal: true);

const _videos = 'GET /api/discover/p1/videos';
const _fallback = 'GET /api/discover/p1/videos/fallback';
const _watched = 'POST /api/discover/p1/videos/watched';

Map<String, dynamic> _video(String? url) => {
  '_id': 'p1',
  'video': url == null ? null : {'url': url, 'index': 0},
};

/// The server behind the real [DiscoverRepository].
class _Api extends Fake implements ApiService {
  /// The videos (and fallback) response body; an [Exception] is thrown.
  Object body = _video(_url);
  bool watchedFails = false;

  /// While set, video requests wait for it.
  Completer<void>? gate;

  final List<String> requests = [];
  final List<Object?> watchedBodies = [];

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    requests.add('GET $path');
    await gate?.future;
    final answer = body;
    if (answer is Exception) throw answer;
    return ApiResponse(statusCode: 200, data: answer);
  }

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    requests.add('POST $path');
    if (path.endsWith('/check-eligibility')) {
      return const ApiResponse(
        statusCode: 200,
        data: {'hasEnoughDiamonds': true},
      );
    }
    watchedBodies.add(data);
    if (watchedFails) throw const ApiException('Server error.');
    return const ApiResponse(statusCode: 200, data: {'success': true});
  }
}

class _Transport implements ChatSocketTransport {
  final Map<String, List<void Function(dynamic)>> handlers = {};
  final List<String> emits = [];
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

  @override
  Stream<RealCallEngineEvent> get events => const Stream.empty();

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

  group('not real, or real and on a call: video, never Agora', () {
    for (final (name, profile, request) in [
      ('isReal false -> videos API', _fake, _videos),
      ('isReal true, isOnCall true -> fallback API', _onCall, _fallback),
    ]) {
      group(name, () {
        test('plays the video; one request however often it is tapped', () async {
          final bloc = await _discover(api);
          bloc
            ..add(DiscoverVideoCallRequested(profile))
            ..add(DiscoverVideoCallRequested(profile));
          await _settle();
          expect(api.requests, [request]);
          expect(bloc.state.realCall, isNull);
          expect(bloc.state.videoCall, profile);
          expect(bloc.state.videos!.callVideoUrl(0), _url);
          expect(bloc.state.busyNotice, 0);

          bloc.add(const DiscoverVideoCallEnded());
          await _settle();
          expect(bloc.state.isCallActive, isFalse);
          await bloc.close();
        });

        for (final (why, body) in <(String, Object)>[
          ('video is null', _video(null)),
          ('empty list', {'_id': 'p1', 'videos': <String>[]}),
          ('URL is not a web address', _video('not a url')),
          ('another partner\'s video', {..._video(_url), '_id': 'other'}),
          ('flag real without a video', {'_id': 'p1', 'flag': 'real'}),
          ('unexpected body', 'nope'),
          ('request fails', const ApiException('Server error.')),
        ]) {
          test('busy when $why', () async {
            api.body = body;
            final bloc = await _discover(api)
              ..add(DiscoverVideoCallRequested(profile));
            await _settle();
            expect(bloc.state.busyNotice, 1);
            expect(bloc.state.isCallActive, isFalse);
            expect(api.requests, [request]);
            await bloc.close();
          });
        }
      });
    }

    test('watched: only after playback starts, once, with the API URL', () async {
      const drive = 'https://drive.google.com/file/d/abc/view';
      api.body = _video(drive);
      final bloc = await _discover(api)
        ..add(const DiscoverVideoCallRequested(_fake));
      await _settle();
      expect(api.watchedBodies, isEmpty);

      bloc
        ..add(const DiscoverVideoCallPlaybackStarted())
        ..add(const DiscoverVideoCallPlaybackStarted());
      await _settle();
      expect(api.requests, [_videos, _watched]);
      expect(api.watchedBodies, [
        {'url': drive},
      ]);
      await bloc.close();
    });

    test('a failing watched request leaves the call playing', () async {
      api.watchedFails = true;
      final bloc = await _discover(api)
        ..add(const DiscoverVideoCallRequested(_onCall));
      await _settle();
      bloc.add(const DiscoverVideoCallPlaybackStarted());
      await _settle();
      expect(api.requests, [_fallback, _watched]);
      expect(bloc.state.videoCall, _onCall);
      expect(bloc.state.busyNotice, 0);
      await bloc.close();
    });

    test('a video the player cannot open: busy, nothing watched', () async {
      final bloc = await _discover(api)
        ..add(const DiscoverVideoCallRequested(_fake));
      await _settle();
      bloc.add(const DiscoverVideoCallPlaybackFailed());
      await _settle();
      expect(bloc.state.videoCall, isNull);
      expect(bloc.state.busyNotice, 1);
      expect(api.watchedBodies, isEmpty);
      await bloc.close();
    });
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
            discover.add(const DiscoverRealCallFinished());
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

    test('accepted in time: Agora, no video request at all', () async {
      await ring();
      accept();
      await noAnswer();
      expect(engine.log, ['join']);
      expect(api.requests, isEmpty);
      expect(discover.state.videoCall, isNull);
    });

    test('no answer: one fallback request, call ended, video plays', () async {
      await ring();
      await noAnswer();
      expect(api.requests, [_fallback]);
      expect(transport.emits, ['call:start', 'call:end']);
      expect(real.state.status, RealCallStatus.idle);
      expect(real.state.endNotice, 0);
      expect(discover.state.videoCall, _free);
      expect(discover.state.realCall, isNull);
      expect(discover.state.continuePrompt, isNull);

      discover.add(const DiscoverVideoCallPlaybackStarted());
      await _settle();
      expect(api.requests, [_fallback, _watched]);
    });

    for (final (why, body) in <(String, Object)>[
      ('no video', _video(null)),
      ('request fails', const ApiException('Server error.')),
    ]) {
      test('no answer and $why: busy, call ended', () async {
        api.body = body;
        await ring();
        await noAnswer();
        expect(discover.state.busyNotice, 1);
        expect(discover.state.isCallActive, isFalse);
        expect(real.state.status, RealCallStatus.idle);
        expect(transport.emits, ['call:start', 'call:end']);
      });
    }

    for (final event in [
      'call:accepted',
      'call:declined',
      'call:missed',
      'call:ended',
    ]) {
      test('$event after the 10 s is ignored: the fallback decides', () async {
        api.gate = Completer();
        await ring();
        await noAnswer();
        transport.server(event, {'callId': 'call1', 'channel': 'call1'});
        await _settle();
        expect(real.state.status, RealCallStatus.ringing);
        api.gate!.complete();
        await _settle();
        expect(engine.log, isNot(contains('join')));
        expect(discover.state.videoCall, _free);
        expect(api.requests, [_fallback]);
      });
    }

    for (final (event, reason) in [
      ('call:declined', null),
      ('call:ended', 'hangup'),
      ('call:ended', 'connection_lost'),
    ]) {
      group('partner cuts the ringing call ($event ${reason ?? ''})', () {
        Future<void> cut() async {
          await ring();
          final data = {'callId': 'call1', 'reason': ?reason};
          transport.server(event, data);
          transport.server(event, data);
          // No waiting for the 10 s.
          await _settle();
        }

        test('fallback at once and only once; its video plays', () async {
          await cut();
          expect(api.requests, [_fallback]);
          expect(discover.state.videoCall, _free);
          expect(real.state.status, RealCallStatus.idle);
          expect(real.state.endNotice, 0);
          // The call is already over on the server.
          expect(transport.emits, ['call:start']);
          await noAnswer();
          expect(api.requests, [_fallback]);
          expect(engine.log, isNot(contains('join')));
        });

        for (final (why, body) in <(String, Object)>[
          ('video is null', _video(null)),
          ('empty response', <String, dynamic>{}),
          ('request fails', const ApiException('Server error.')),
        ]) {
          test('busy when $why', () async {
            api.body = body;
            await cut();
            expect(api.requests, [_fallback]);
            expect(discover.state.busyNotice, 1);
            expect(discover.state.isCallActive, isFalse);
            expect(real.state.status, RealCallStatus.idle);
          });
        }
      });
    }

    for (final (why, event, data) in <(String, String, Map<String, Object>)>[
      ('call:missed', 'call:missed', {'callId': 'call1'}),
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
        expect(api.requests, isNot(contains(_fallback)));
      });
    }

    test('the user ending the ringing call: no fallback', () async {
      await ring();
      real.add(const RealCallEndPressed());
      await _settle();
      transport.acks.last({'call': {}});
      await noAnswer();
      expect(api.requests, isNot(contains(_fallback)));
      expect(discover.state.videoCall, isNull);
    });

    test('partner ends an accepted call: no fallback', () async {
      await ring();
      accept();
      await _settle();
      transport.server('call:ended', {'callId': 'call1', 'reason': 'hangup'});
      await noAnswer();
      expect(api.requests, isNot(contains(_fallback)));
      expect(discover.state.videoCall, isNull);
    });

    test('End while the fallback loads: its video is dropped', () async {
      api.gate = Completer();
      await ring();
      await noAnswer();
      real.add(const RealCallEndPressed());
      await _settle();
      expect(real.state.status, RealCallStatus.idle);
      api.gate!.complete();
      await _settle();
      expect(discover.state.videoCall, isNull);
      expect(discover.state.busyNotice, 0);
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

  group('video call screen playback', () {
    late FakeVideoPlatform video;
    late List<String> events;

    Future<void> pumpScreen(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(
              value: PermissionRepository(
                service: _Permissions(PermissionResult.permanentlyDenied),
                prefs: prefs,
              ),
            ),
            RepositoryProvider.value(value: const StartupPopups()),
          ],
          child: MaterialApp(
            home: VideoCallScreen(
              profile: _fake,
              videoUrl: _url,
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
      video = FakeVideoPlatform.install();
      events = [];
    });

    testWidgets('started once the video moves, ended when it finishes', (
      tester,
    ) async {
      await pumpScreen(tester);
      expect(video.opened, [_url]);
      await tester.pump(const Duration(seconds: 2));
      expect(events, isEmpty, reason: 'play() alone is not playback');

      video.position = const Duration(seconds: 1);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 1));
      expect(events, ['started']);
      expect(find.text('00:01'), findsOneWidget);

      video.complete();
      await tester.pump(const Duration(milliseconds: 500));
      expect(events, ['started', 'end']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a video that cannot open reports failure only', (
      tester,
    ) async {
      video.failToOpen = true;
      await pumpScreen(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(events, ['failed']);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
