import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/data/models/partner_videos_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/free_call_repository.dart';
import 'package:mitra_user_app/data/repositories/real_call_repository.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_video_call_bloc.dart';
import 'package:mitra_user_app/features/real_call/bloc/real_call_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Transport implements ChatSocketTransport {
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

class _Engine implements RealCallEngine {
  final List<String> log = [];
  Object? joinError;
  final _events = StreamController<RealCallEngineEvent>.broadcast();

  @override
  Stream<RealCallEngineEvent> get events => _events.stream;

  void push(RealCallEngineEvent e) => _events.add(e);

  @override
  Future<void> join({
    required String channel,
    required String token,
    required int uid,
  }) async {
    log.add('join $channel $token $uid');
    final e = joinError;
    if (e != null) throw e;
  }

  @override
  Future<void> leave() async => log.add('leave');

  @override
  Future<void> setMuted(bool muted) async => log.add('muted=$muted');

  @override
  Future<void> switchCamera() async => log.add('flip');

  @override
  Widget localView() => const SizedBox();

  @override
  Widget remoteView(int uid) => const SizedBox();

  @override
  Future<void> dispose() async {}
}

class _Permissions extends PermissionService {
  PermissionResult result = PermissionResult.granted;
  final List<AppPermission> requested = [];

  @override
  Future<PermissionResult> status(AppPermission permission) async => result;

  @override
  Future<PermissionResult> request(AppPermission permission) async {
    requested.add(permission);
    return result;
  }
}

const _partner = ProfileModel(id: 'p1', name: 'Meera');
const _myId = '6b0e9809f4645b4a7d3ae166';

Future<void> _settle() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _FakeDiscover extends Fake implements DiscoverRepository {
  _FakeDiscover(this.response);
  final PartnerVideosResponse response;
  final List<String> videoRequests = [];

  @override
  Future<PartnerVideosResponse> getPartnerVideos(String partnerId) async {
    videoRequests.add(partnerId);
    return response;
  }
}

void main() {
  group('videos API: the three conditions', () {
    PartnerVideosResponse parse(Map<String, dynamic> j) =>
        PartnerVideosResponse.fromJson(j);

    test('flag real and video null: a real call', () {
      final r = parse({'_id': 'p1', 'flag': 'real', 'video': null});
      expect(r.isRealCall, isTrue);
      expect(r.callVideoUrl(0), isNull);
    });

    test('flag video with a URL: the existing video flow', () {
      final r = parse({
        '_id': 'p1',
        'flag': 'video',
        'video': {'url': 'https://cdn.test/a.mp4'},
      });
      expect(r.isRealCall, isFalse);
      expect(r.callVideoUrl(0), isNotNull);
    });

    test('flag video without a URL (null, missing or empty): no call', () {
      for (final video in [
        null,
        <String, dynamic>{},
        {'url': null},
        {'url': ''},
        {'url': '  '},
      ]) {
        final r = parse({'_id': 'p1', 'flag': 'video', 'video': video});
        expect(r.isRealCall, isFalse, reason: '$video');
        expect(r.callVideoUrl(0), isNull, reason: '$video');
      }
    });

    test('older responses (no flag) are not real calls', () {
      final r = parse({
        '_id': 'p1',
        'video': {'url': 'https://cdn.test/a.mp4'},
      });
      expect(r.isRealCall, isFalse);
      expect(r.callVideoUrl(0), isNotNull);
    });

    test('real with a video URL plays the video, not a real call', () {
      final r = parse({
        '_id': 'p1',
        'flag': 'real',
        'video': {'url': 'https://cdn.test/a.mp4'},
      });
      expect(r.isRealCall, isFalse);
    });
  });

  group('Discover call tap', () {
    Future<DiscoverVideoCallBloc> bloc(
      PartnerVideosResponse response,
      _FakeDiscover repo,
    ) async {
      SharedPreferences.setMockInitialValues({'free_call_used': true});
      return DiscoverVideoCallBloc(
        repository: repo,
        freeCall: FreeCallRepository(
          prefs: await SharedPreferences.getInstance(),
        ),
      );
    }

    test('real: sets realCall; no video call, no dialogs', () async {
      final repo = _FakeDiscover(
        const PartnerVideosResponse(id: 'p1', flag: 'real'),
      );
      final b = await bloc(repo.response, repo);
      b.add(const DiscoverVideoCallRequested(_partner));
      await _settle();
      expect(b.state.realCall, _partner);
      expect(b.state.videoCall, isNull);
      expect(b.state.accessNotice, 0);
      expect(b.state.busyNotice, 0);
      expect(b.state.isCallActive, isTrue);
      expect(repo.videoRequests, ['p1'], reason: 'one API call');
      // A second tap meanwhile starts nothing.
      b.add(const DiscoverVideoCallRequested(_partner));
      await _settle();
      expect(repo.videoRequests, ['p1']);
      b.add(const DiscoverRealCallFinished());
      await _settle();
      expect(b.state.isCallActive, isFalse);
      await b.close();
    });

    test(
      'video with a URL: the existing video flow (diamonds dialog)',
      () async {
        final repo = _FakeDiscover(
          const PartnerVideosResponse(
            id: 'p1',
            flag: 'video',
            video: 'https://cdn.test/a.mp4',
          ),
        );
        final b = await bloc(repo.response, repo);
        b.add(const DiscoverVideoCallRequested(_partner));
        await _settle();
        expect(b.state.realCall, isNull);
        expect(b.state.pendingProfile, _partner);
        expect(b.state.accessNotice, 1);
        await b.close();
      },
    );

    test('offline partner (flag video + URL): the existing video flow is '
        'unchanged, no real call', () async {
      final repo = _FakeDiscover(
        const PartnerVideosResponse(
          id: 'p1',
          flag: 'video',
          video: 'https://cdn.test/a.mp4',
        ),
      );
      final b = await bloc(repo.response, repo);
      b.add(
        const DiscoverVideoCallRequested(
          ProfileModel(id: 'p1', name: 'Meera', isOnline: false),
        ),
      );
      await _settle();
      expect(b.state.realCall, isNull);
      expect(b.state.pendingProfile?.id, 'p1');
      await b.close();
    });

    test('video without a URL: Host Busy, no real call', () async {
      final repo = _FakeDiscover(
        const PartnerVideosResponse(id: 'p1', flag: 'video'),
      );
      final b = await bloc(repo.response, repo);
      b.add(const DiscoverVideoCallRequested(_partner));
      await _settle();
      expect(b.state.realCall, isNull);
      expect(b.state.videoCall, isNull);
      expect(b.state.busyNotice, 1);
      expect(b.state.isCallActive, isFalse);
      await b.close();
    });
  });

  group('RealCallBloc', () {
    late _Transport transport;
    late ChatSocketService socket;
    late _Engine engine;
    late _Permissions permissions;
    late RealCallBloc bloc;
    late TokenManager tokens;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tokens = TokenManager(await SharedPreferences.getInstance());
      await tokens.saveSession(token: 'jwt', userId: _myId, isGuest: false);
      transport = _Transport();
      socket = ChatSocketService(
        tokenManager: tokens,
        url: 'https://host',
        transportFactory: (_, _) => transport,
      )..connect();
      transport.server('connect');
      engine = _Engine();
      permissions = _Permissions();
      bloc = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: permissions,
      );
    });

    tearDown(() async {
      await bloc.close();
      await socket.dispose();
    });

    Future<void> startAndRing() async {
      bloc.add(const RealCallRequested(_partner));
      await _settle();
      expect(transport.emits.single.$1, 'call:start');
      expect(transport.emits.single.$2, {'partnerId': 'p1'});
      expect(bloc.state.status, RealCallStatus.starting);
      transport.acks.single({
        'call': {'_id': 'call1'},
        'channel': 'call1',
        'token': 'agora-token',
      });
      await _settle();
      expect(bloc.state.status, RealCallStatus.ringing);
    }

    test('agora uid is the last 8 hex digits of the id (server formula)', () {
      expect(agoraUidFromId(_myId), int.parse('7d3ae166', radix: 16));
    });

    test('full call: ringing, accepted, joined, remote video, End', () async {
      await startAndRing();
      transport.server('call:accepted', {
        'callId': 'call1',
        'channel': 'call1',
      });
      await _settle();
      expect(bloc.state.status, RealCallStatus.connecting);
      // Joins the channel with the call:start token and the derived uid.
      expect(
        engine.log.where((l) => l.startsWith('join')).single,
        'join call1 agora-token ${agoraUidFromId(_myId)}',
      );
      engine.push(const RealCallJoined());
      await _settle();
      expect(bloc.state.status, RealCallStatus.active);
      engine.push(const RealCallRemoteJoined(42));
      await _settle();
      expect(bloc.state.remoteUid, 42);

      bloc.add(const RealCallMuteToggled());
      bloc.add(const RealCallCameraFlipped());
      await _settle();
      expect(bloc.state.isMuted, isTrue);
      expect(engine.log, containsAll(['muted=true', 'flip']));

      bloc.add(const RealCallEndPressed());
      await _settle();
      // call:end {callId} is emitted even though the channel is left locally.
      expect(transport.emits.last.$1, 'call:end');
      expect(transport.emits.last.$2, {'callId': 'call1'});
      transport.acks.last({'call': {}, 'diamondBalance': 90});
      await _settle();
      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.profile, isNull);
      expect(bloc.state.endNotice, 1);
      expect(bloc.state.endMessage, startsWith('Call ended'));
      expect(engine.log.last, 'leave');
    });

    test('declined: ringing screen closes with a message, no Agora', () async {
      await startAndRing();
      transport.server('call:declined', {'callId': 'call1'});
      await _settle();
      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.endMessage, 'The host declined the call');
      expect(engine.log.where((l) => l.startsWith('join')), isEmpty);
    });

    test('missed (30 s without an answer)', () async {
      await startAndRing();
      transport.server('call:missed', {'callId': 'call1'});
      await _settle();
      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.endMessage, 'The host did not answer');
    });

    test(
      'partner ends it / diamonds run out: call:ended with the reason',
      () async {
        await startAndRing();
        transport.server('call:accepted', {
          'callId': 'call1',
          'channel': 'call1',
        });
        await _settle();
        engine.push(const RealCallJoined());
        await _settle();
        transport.server('call:ended', {
          'callId': 'call1',
          'durationSeconds': 61,
          'reason': 'out_of_diamonds',
        });
        await _settle();
        expect(bloc.state.status, RealCallStatus.idle);
        expect(bloc.state.endMessage, 'Your diamonds ran out. The call ended.');
        expect(engine.log.last, 'leave');
        // The server already ended it: no call:end is sent back.
        expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);
      },
    );

    test('call:start error (busy, offline, no diamonds) is shown', () async {
      bloc.add(const RealCallRequested(_partner));
      await _settle();
      transport.acks.single({'error': 'Partner is busy'});
      await _settle();
      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.endMessage, 'Partner is busy');
      expect(engine.log.where((l) => l.startsWith('join')), isEmpty);
    });

    test(
      'offline partner: the server refuses call:start, nothing starts',
      () async {
        bloc.add(const RealCallRequested(_partner));
        await _settle();
        transport.acks.single({'error': 'Partner is offline'});
        await _settle();
        expect(bloc.state.status, RealCallStatus.idle);
        expect(bloc.state.endMessage, 'Partner is offline');
        expect(engine.log.where((l) => l.startsWith('join')), isEmpty);
        // The user can try again later (a new call:start is allowed).
        bloc.add(const RealCallRequested(_partner));
        await _settle();
        expect(
          transport.emits.where((e) => e.$1 == 'call:start'),
          hasLength(2),
        );
      },
    );

    test('permission denied: no call is started', () async {
      permissions.result = PermissionResult.denied;
      bloc.add(const RealCallRequested(_partner));
      await _settle();
      expect(transport.emits, isEmpty);
      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.endMessage, contains('permission'));
    });

    test('events of another call are ignored', () async {
      await startAndRing();
      transport.server('call:declined', {'callId': 'other'});
      transport.server('call:ended', {'callId': 'other', 'durationSeconds': 5});
      await _settle();
      expect(bloc.state.status, RealCallStatus.ringing);
    });

    test('End while ringing cancels with call:end', () async {
      await startAndRing();
      bloc.add(const RealCallEndPressed());
      await _settle();
      expect(transport.emits.last.$1, 'call:end');
      transport.acks.last({'call': {}});
      await _settle();
      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.endMessage, 'Call cancelled');
    });

    test('Agora join failure ends the call on the server too', () async {
      engine.joinError = StateError('boom');
      await startAndRing();
      transport.server('call:accepted', {
        'callId': 'call1',
        'channel': 'call1',
      });
      await _settle();
      expect(transport.emits.last.$1, 'call:end');
      transport.acks.last({'call': {}});
      await _settle();
      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.endMessage, "Couldn't start the call. Try again.");
    });

    test('a second request while a call is on starts nothing', () async {
      await startAndRing();
      bloc.add(const RealCallRequested(_partner));
      await _settle();
      expect(transport.emits.where((e) => e.$1 == 'call:start'), hasLength(1));
    });
  });
}
