import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/data/models/call_eligibility_response.dart';
import 'package:mitra_user_app/data/models/call_token.dart';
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
const _realPartner = ProfileModel(id: 'p1', name: 'Meera', isReal: true);
const _myId = '6b0e9809f4645b4a7d3ae166';

Future<void> _settle() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _FakeDiscover extends Fake implements DiscoverRepository {
  /// check-eligibility requests sent (partner ids), and how they answer.
  final List<String> eligibilityRequests = [];
  bool hasEnoughDiamonds = true;

  @override
  Future<CallEligibilityResponse> checkCallEligibility(
    String partnerId,
  ) async {
    eligibilityRequests.add(partnerId);
    return CallEligibilityResponse(hasEnoughDiamonds: hasEnoughDiamonds);
  }

  CallToken nextToken = const CallToken(
    callId: 'call-fb',
    channel: 'fb1',
    token: 'tok-fb',
    uid: 77,
    publisherUid: 88,
  );
  ApiException? tokenError;

  @override
  Future<CallToken> getCallToken(
    String partnerId, {
    CallerRole initiatedBy = CallerRole.user,
  }) async {
    final err = tokenError;
    if (err != null) throw err;
    return nextToken;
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
    Future<DiscoverVideoCallBloc> bloc(_FakeDiscover repo) async {
      SharedPreferences.setMockInitialValues({'free_call_used': true});
      return DiscoverVideoCallBloc(
        repository: repo,
        freeCall: FreeCallRepository(
          prefs: await SharedPreferences.getInstance(),
        ),
      );
    }

    test(
      'eligible partner (isReal or not): check-eligibility then sets realCall',
      () async {
        final repo = _FakeDiscover();
        repo.hasEnoughDiamonds = true;
        final b = await bloc(repo);
        b.add(const DiscoverVideoCallRequested(_realPartner));
        await _settle();
        expect(repo.eligibilityRequests, ['p1']);
        expect(b.state.realCall, _realPartner);
        expect(b.state.videoCall, isNull);
        expect(b.state.accessNotice, 0);
        expect(b.state.connectionErrorNotice, 0);
        expect(b.state.isCallActive, isTrue);
        // A second tap meanwhile starts nothing.
        b.add(const DiscoverVideoCallRequested(_realPartner));
        await _settle();
        expect(b.state.realCall, _realPartner);
        // The real call ended: check-eligibility is asked for the partner,
        // and the Continue Call dialog offers to carry on with the answer
        // (still "active": nothing else may start).
        repo.hasEnoughDiamonds = false;
        b.add(const DiscoverRealCallFinished());
        await _settle();
        expect(repo.eligibilityRequests, ['p1', 'p1']);
        expect(b.state.realCall, isNull);
        expect(b.state.continuePrompt, _realPartner);
        expect(b.state.continueNotice, isNot(0));
        expect(b.state.hasEnoughDiamonds, isFalse);
        expect(b.state.isCallActive, isTrue);
        // Closing that dialog without the ad: nothing more happens.
        b.add(const DiscoverVideoCallContinueDismissed());
        await _settle();
        expect(b.state.continuePrompt, isNull);
        expect(b.state.isCallActive, isFalse);
        await b.close();
      },
    );

    test(
      'real call ended, Watch Ad to Continue: reconnects the same partner '
      'directly through Agora, no request',
      () async {
        final repo = _FakeDiscover();
        repo.hasEnoughDiamonds = true;
        final b = await bloc(repo);
        b.add(const DiscoverVideoCallRequested(_realPartner));
        await _settle();
        b.add(const DiscoverRealCallFinished());
        await _settle();
        expect(b.state.hasEnoughDiamonds, isTrue);
        b.add(const DiscoverVideoCallContinueRequested());
        await _settle();
        expect(b.state.realCall, _realPartner);
        expect(b.state.continuePrompt, isNull);
        await b.close();
      },
    );

    test('not a real partner: also checks eligibility and starts call:start', () async {
      final repo = _FakeDiscover();
      final b = await bloc(repo);
      b.add(const DiscoverVideoCallRequested(_partner));
      await _settle();
      expect(repo.eligibilityRequests, ['p1']);
      expect(b.state.realCall, _partner);
      expect(b.state.videoCall, isNull);
      expect(b.state.connectionErrorNotice, 0);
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
      // Agora confirmed the join: call:joined is emitted for this call.
      expect(transport.emits.last.$1, 'call:joined');
      expect(transport.emits.last.$2, {'callId': 'call1'});
      transport.acks.last({'ok': true});
      await _settle();

      engine.push(const RealCallRemoteJoined(42));
      await _settle();
      expect(bloc.state.remoteUid, 42);

      // The server bills a minute: the live balance lands in the state.
      transport.server('call:diamonds_deducted', {
        'callId': 'call1',
        'diamondsCharged': 10,
        'diamondBalance': 90,
      });
      await _settle();
      expect(bloc.state.diamondBalance, 90);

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
      // The next call starts with no balance carried over from the last one.
      expect(bloc.state.diamondBalance, isNull);
      expect(engine.log.last, 'leave');
    });

    test(
      'call:joined ack error is swallowed (logged, not surfaced)',
      () async {
        await startAndRing();
        transport.server('call:accepted', {
          'callId': 'call1',
          'channel': 'call1',
        });
        await _settle();
        engine.push(const RealCallJoined());
        await _settle();
        expect(transport.emits.last.$1, 'call:joined');
        transport.acks.last({'error': 'Call is not ongoing'});
        await _settle();
        // The call stays active: a call:joined failure never ends the call.
        expect(bloc.state.status, RealCallStatus.active);
      },
    );

    test('Case 2: declined while ringing closes calling screen and shows '
        'Partner is Busy dialog (no fallback, no Agora)', () async {
      await startAndRing();
      transport.server('call:declined', {'callId': 'call1'});
      await _settle();
      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.busyDialogNotice, 1);
      expect(bloc.state.noAnswerNotice, 0);
      expect(bloc.state.endNotice, 0);
      expect(engine.log.where((l) => l.startsWith('join')), isEmpty);
    });

    test('Case 4: call:missed triggers noAnswerNotice for agora-token fallback', () async {
      await startAndRing();
      transport.server('call:missed', {'callId': 'call1'});
      await _settle();
      expect(bloc.state.noAnswerNotice, 1);
      expect(bloc.state.status, RealCallStatus.ringing);
    });

    test('Case 3: call:start ack uid is used when joining Agora', () async {
      bloc.add(const RealCallRequested(_partner));
      await _settle();
      transport.acks.single({
        'call': {'_id': 'call1'},
        'channel': 'call1',
        'token': 'agora-token',
        'uid': 123456,
      });
      await _settle();
      transport.server('call:accepted', {'callId': 'call1', 'channel': 'call1'});
      await _settle();
      expect(
        engine.log.where((l) => l.startsWith('join')).single,
        'join call1 agora-token 123456',
      );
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

    test('Case 5: Partner is busy enters ringing wait and fires noAnswerNotice after timeout', () async {
      await bloc.close();
      bloc = RealCallBloc(
        repository: RealCallRepository(socket: socket, tokenManager: tokens),
        engine: engine,
        permissions: permissions,
        noAnswerTimeout: const Duration(milliseconds: 100),
      );
      bloc.add(const RealCallRequested(_partner));
      await _settle();
      transport.acks.single({'error': 'Partner is busy'});
      await _settle();
      expect(bloc.state.status, RealCallStatus.ringing);
      expect(bloc.state.noAnswerNotice, 0);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await _settle();
      expect(bloc.state.noAnswerNotice, 1);
    });

    test('other call:start error (e.g. generic error) is shown', () async {
      bloc.add(const RealCallRequested(_partner));
      await _settle();
      transport.acks.single({'error': 'Unable to start call'});
      await _settle();
      expect(bloc.state.status, RealCallStatus.idle);
      expect(bloc.state.endMessage, 'Unable to start call');
      expect(engine.log.where((l) => l.startsWith('join')), isEmpty);
    });

    test(
      'Case 1: offline partner closes calling screen and triggers offlineDialogNotice',
      () async {
        bloc.add(const RealCallRequested(_partner));
        await _settle();
        transport.acks.single({'error': 'Partner is offline'});
        await _settle();
        expect(bloc.state.status, RealCallStatus.idle);
        expect(bloc.state.offlineDialogNotice, 1);
        expect(bloc.state.endNotice, 0);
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

    test(
      'permission denied: call starts with camera off and muted, '
      'toggling requests permission',
      () async {
        permissions.result = PermissionResult.denied;
        bloc.add(const RealCallRequested(_partner));
        await _settle();
        expect(transport.emits, hasLength(1));
        expect(bloc.state.status, RealCallStatus.starting);
        expect(bloc.state.isCameraOff, isTrue);
        expect(bloc.state.isMuted, isTrue);
        expect(permissions.requested, isEmpty);

        // Ring -> accept -> active
        transport.acks.first({
          'call': {'_id': 'c-1'},
          'channel': 'ch-1',
          'token': 'tk',
        });
        await _settle();
        transport.server('call:accepted', {'callId': 'c-1', 'channel': 'ch-1'});
        await _settle();
        engine.push(const RealCallJoined());
        await _settle();
        expect(bloc.state.status, RealCallStatus.active);

        // Tapping unmute requests microphone permission; denied keeps it muted.
        bloc.add(const RealCallMuteToggled());
        await _settle();
        expect(permissions.requested, [AppPermission.microphone]);
        expect(bloc.state.isMuted, isTrue);

        // Tapping camera on requests camera permission; denied keeps it off.
        bloc.add(const RealCallCameraToggled());
        await _settle();
        expect(permissions.requested, [
          AppPermission.microphone,
          AppPermission.camera,
        ]);
        expect(bloc.state.isCameraOff, isTrue);

        // Once granted, toggling turns mic and camera on.
        permissions.result = PermissionResult.granted;
        bloc.add(const RealCallMuteToggled());
        bloc.add(const RealCallCameraToggled());
        await _settle();
        expect(bloc.state.isMuted, isFalse);
        expect(bloc.state.isCameraOff, isFalse);
      },
    );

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

    group('incoming calls (a partner calling this user)', () {
      void ring() => transport.server('call:incoming', {
        'callId': 'call1',
        'channel': 'chan1',
        'caller': {'id': 'p1', 'name': 'Meera', 'avatarUrl': '/a.jpg'},
      });

      test('shows the caller and waits for Accept/Decline', () async {
        ring();
        await _settle();
        expect(bloc.state.status, RealCallStatus.incoming);
        expect(bloc.state.profile?.id, 'p1');
        expect(bloc.state.profile?.name, 'Meera');
        expect(bloc.state.profile?.avatarUrl, '/a.jpg');
      });

      test('Accept: call:respond, joins with the ack token, then '
          'call:joined once Agora confirms', () async {
        ring();
        await _settle();
        bloc.add(const RealCallAcceptPressed());
        await _settle();
        expect(transport.emits.last.$1, 'call:respond');
        expect(transport.emits.last.$2, {'callId': 'call1', 'accept': true});
        transport.acks.last({'token': 'agora-token'});
        await _settle();
        expect(bloc.state.status, RealCallStatus.connecting);
        expect(
          engine.log.where((l) => l.startsWith('join')).single,
          'join chan1 agora-token ${agoraUidFromId(_myId)}',
        );
        engine.push(const RealCallJoined());
        await _settle();
        expect(bloc.state.status, RealCallStatus.active);
        expect(transport.emits.last.$1, 'call:joined');
        expect(transport.emits.last.$2, {'callId': 'call1'});
      });

      test('Decline: call:respond accept=false, closes with no message', () async {
        ring();
        await _settle();
        bloc.add(const RealCallDeclinePressed());
        await _settle();
        expect(transport.emits.last.$1, 'call:respond');
        expect(transport.emits.last.$2, {'callId': 'call1', 'accept': false});
        transport.acks.last({'ok': true});
        await _settle();
        expect(bloc.state.status, RealCallStatus.idle);
        expect(bloc.state.profile, isNull);
        expect(bloc.state.endNotice, 0);
        expect(bloc.state.endMessage, isNull);
        expect(engine.log.where((l) => l.startsWith('join')), isEmpty);
      });

      test('already on a call: auto-declined, current call untouched', () async {
        await startAndRing();
        ring();
        await _settle();
        expect(transport.emits.last.$1, 'call:respond');
        expect(transport.emits.last.$2, {'callId': 'call1', 'accept': false});
        expect(bloc.state.status, RealCallStatus.ringing);
        expect(bloc.state.profile, _partner);
      });

      test('the caller gives up (call:missed) before we answer: dismissed '
          'quietly', () async {
        ring();
        await _settle();
        transport.server('call:missed', {'callId': 'call1'});
        await _settle();
        expect(bloc.state.status, RealCallStatus.idle);
        expect(bloc.state.endNotice, 0);
        expect(bloc.state.endMessage, isNull);
      });

      test('the caller hangs up (call:ended) before we answer: dismissed '
          'quietly', () async {
        ring();
        await _settle();
        transport.server('call:ended', {
          'callId': 'call1',
          'reason': 'hangup',
        });
        await _settle();
        expect(bloc.state.status, RealCallStatus.idle);
        expect(bloc.state.endNotice, 0);
        expect(bloc.state.endMessage, isNull);
      });

      test('permission denied on Accept: declines, shows the permission '
          'message', () async {
        ring();
        await _settle();
        permissions.result = PermissionResult.denied;
        bloc.add(const RealCallAcceptPressed());
        await _settle();
        expect(transport.emits.last.$1, 'call:respond');
        expect(transport.emits.last.$2, {'callId': 'call1', 'accept': false});
        expect(bloc.state.status, RealCallStatus.idle);
        expect(bloc.state.endMessage, contains('permission'));
      });
    });

    group('auto-ends after realCallDuration (a real call is kept up for '
        '60 s)', () {
      // Short enough to keep the suite fast, long enough that it never
      // fires during join()'s own settling (only during the test's own
      // explicit wait below).
      const testDuration = Duration(milliseconds: 400);
      const testPromptTimeout = Duration(milliseconds: 200);
      const pastDuration = Duration(milliseconds: 700);

      Future<void> join() async {
        // Replace setUp's default-duration bloc; close it first so it is
        // not left listening to the same shared transport/engine streams.
        await bloc.close();
        bloc = RealCallBloc(
          repository: RealCallRepository(socket: socket, tokenManager: tokens),
          engine: engine,
          permissions: permissions,
          realCallDuration: testDuration,
          continuePromptTimeout: testPromptTimeout,
        );
        bloc.add(const RealCallRequested(_partner));
        await _settle();
        transport.acks.single({
          'call': {'_id': 'call1'},
          'channel': 'call1',
          'token': 'agora-token',
        });
        await _settle();
        transport.server('call:accepted', {
          'callId': 'call1',
          'channel': 'call1',
        });
        await _settle();
        engine.push(const RealCallJoined());
        await _settle();
        expect(bloc.state.status, RealCallStatus.active);
      }

      test('paid real call stays active past realCallDuration without local Continue popup or auto call:end', () async {
        await join();
        await Future<void>.delayed(pastDuration);
        await _settle();
        expect(bloc.state.continueCallNotice, 0);
        expect(bloc.state.status, RealCallStatus.active);
        expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);

        bloc.add(const RealCallEndPressed());
        await _settle();
        transport.acks.last({'call': {}});
        await _settle();
        expect(bloc.state.status, RealCallStatus.idle);
      });

      test('the server ending it first (call:ended) is not followed by a '
          'second, local call:end once the duration is also up', () async {
        await join();
        transport.server('call:ended', {
          'callId': 'call1',
          'durationSeconds': 12,
          'reason': 'hangup',
        });
        await _settle();
        expect(bloc.state.status, RealCallStatus.idle);
        expect(bloc.state.endNotice, 1);
        expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);
        // The auto-end timer is due meanwhile: it must not fire a second
        // call:end or a second end-notice.
        await Future<void>.delayed(pastDuration);
        await _settle();
        expect(transport.emits.where((e) => e.$1 == 'call:end'), isEmpty);
        expect(bloc.state.endNotice, 1);
      });

      test('pressing End before the duration is up: no later, second '
          'call:end from the auto-end timer', () async {
        await join();
        bloc.add(const RealCallEndPressed());
        await _settle();
        expect(transport.emits.where((e) => e.$1 == 'call:end'), hasLength(1));
        transport.acks.last({'call': {}});
        await _settle();
        expect(bloc.state.endNotice, 1);
        await Future<void>.delayed(pastDuration);
        await _settle();
        expect(transport.emits.where((e) => e.$1 == 'call:end'), hasLength(1));
        expect(bloc.state.endNotice, 1);
      });

      test('closing the bloc mid-call cancels the auto-end timer too (no '
          'late event on a closed bloc)', () async {
        await join();
        await bloc.close();
        // close() itself sends exactly one call:end (it always has, for a
        // call active when Home disposes mid-call); the auto-end timer
        // must not add a second one, now or later.
        expect(transport.emits.where((e) => e.$1 == 'call:end'), hasLength(1));
        final before = transport.emits.length;
        await Future<void>.delayed(pastDuration);
        expect(transport.emits.length, before);
      });
    });

    group('no answer within 10 s: falls back to a video', () {
      const testTimeout = Duration(milliseconds: 400);
      const pastTimeout = Duration(milliseconds: 700);

      Future<void> ringWithShortTimeout() async {
        await bloc.close();
        bloc = RealCallBloc(
          repository: RealCallRepository(socket: socket, tokenManager: tokens),
          engine: engine,
          permissions: permissions,
          noAnswerTimeout: testTimeout,
        );
        bloc.add(const RealCallRequested(_partner));
        await _settle();
        transport.acks.single({
          'call': {'_id': 'call1'},
          'channel': 'call1',
          'token': 'agora-token',
        });
        await _settle();
        expect(bloc.state.status, RealCallStatus.ringing);
      }

      test(
        'no answer: a notice fires, the connecting screen does not change '
        '(no message, no idle)',
        () async {
          await ringWithShortTimeout();
          await Future<void>.delayed(pastTimeout);
          await _settle();
          expect(bloc.state.noAnswerNotice, 1);
          expect(bloc.state.status, RealCallStatus.ringing);
          expect(bloc.state.profile, _partner);
          expect(bloc.state.endNotice, 0);
        },
      );

      test(
        'call:accepted before the timeout cancels it: no notice, ever',
        () async {
          await ringWithShortTimeout();
          transport.server('call:accepted', {
            'callId': 'call1',
            'channel': 'call1',
          });
          await _settle();
          await Future<void>.delayed(pastTimeout);
          await _settle();
          expect(bloc.state.noAnswerNotice, 0);
        },
      );

      test(
        'RealCallCancelSilently ends the call with no message and no '
        'end-notice bump',
        () async {
          await ringWithShortTimeout();
          await Future<void>.delayed(pastTimeout);
          await _settle();
          expect(bloc.state.noAnswerNotice, 1);
          bloc.add(const RealCallCancelSilently());
          await _settle();
          expect(transport.emits.last.$1, 'call:end');
          transport.acks.last({'call': {}});
          await _settle();
          expect(bloc.state.status, RealCallStatus.idle);
          expect(bloc.state.profile, isNull);
          expect(bloc.state.endNotice, 0);
          expect(bloc.state.endMessage, isNull);
        },
      );
    });

    group('fake partner (publisherUid in call:start ack)', () {
      // Helper: starts a call and immediately delivers a call:start ack that
      // includes publisherUid — the fake-partner path.
      Future<void> startFakeCall({int publisherUid = 999999}) async {
        bloc.add(const RealCallRequested(_partner));
        await _settle();
        expect(transport.emits.single.$1, 'call:start');
        transport.acks.single({
          'call': {'_id': 'call1'},
          'channel': 'call1',
          'token': 'agora-token',
          'publisherUid': publisherUid,
        });
        await _settle();
      }

      test(
        'skips ringing: goes straight to connecting and joins Agora '
        'without waiting for call:accepted',
        () async {
          await startFakeCall();
          // Must never have entered the ringing state.
          expect(bloc.state.status, RealCallStatus.connecting);
          // publisherUid is stored in the state for the call screen.
          expect(bloc.state.publisherUid, 999999);
          // Agora was joined immediately using the call:start token and uid.
          expect(
            engine.log.where((l) => l.startsWith('join')).single,
            'join call1 agora-token ${agoraUidFromId(_myId)}',
          );
          // No noAnswerTimer fired (it was never started).
          expect(bloc.state.noAnswerNotice, 0);
        },
      );

      test(
        'Agora join confirmed: transitions to active and emits call:joined '
        '(billing starts)',
        () async {
          await startFakeCall();
          engine.push(const RealCallJoined());
          await _settle();
          expect(bloc.state.status, RealCallStatus.active);
          // publisherUid is preserved through the active transition.
          expect(bloc.state.publisherUid, 999999);
          // call:joined must be sent so the server starts billing.
          expect(transport.emits.last.$1, 'call:joined');
          expect(transport.emits.last.$2, {'callId': 'call1'});
        },
      );

      test(
        'remote video from publisherUid appears once RealCallRemoteJoined '
        'fires for that uid',
        () async {
          await startFakeCall();
          engine.push(const RealCallJoined());
          await _settle();
          engine.push(const RealCallRemoteJoined(999999));
          await _settle();
          expect(bloc.state.remoteUid, 999999);
          expect(bloc.state.publisherUid, 999999);
        },
      );

      test(
        'End pressed while connecting: call:end sent, call closes cleanly',
        () async {
          await startFakeCall();
          expect(bloc.state.status, RealCallStatus.connecting);
          bloc.add(const RealCallEndPressed());
          await _settle();
          expect(transport.emits.last.$1, 'call:end');
          expect(transport.emits.last.$2, {'callId': 'call1'});
          transport.acks.last({'call': {}});
          await _settle();
          expect(bloc.state.status, RealCallStatus.idle);
          expect(bloc.state.publisherUid, isNull);
          expect(engine.log.last, 'leave');
        },
      );

      test(
        'call:ended from server while active: closes with duration message, '
        'publisherUid cleared',
        () async {
          await startFakeCall();
          engine.push(const RealCallJoined());
          await _settle();
          transport.acks.last({'ok': true}); // call:joined ack
          transport.server('call:ended', {
            'callId': 'call1',
            'durationSeconds': 30,
            'reason': 'hangup',
          });
          await _settle();
          expect(bloc.state.status, RealCallStatus.idle);
          expect(bloc.state.endNotice, 1);
          expect(bloc.state.endMessage, startsWith('Call ended'));
          expect(bloc.state.publisherUid, isNull);
          expect(engine.log.last, 'leave');
        },
      );

      test(
        'a later call:accepted event (arriving out of order) is ignored '
        'because status is not ringing',
        () async {
          await startFakeCall();
          engine.push(const RealCallJoined());
          await _settle();
          // Stray call:accepted for the same callId must not re-join.
          final joinsBefore =
              engine.log.where((l) => l.startsWith('join')).length;
          transport.server('call:accepted', {
            'callId': 'call1',
            'channel': 'call1',
          });
          await _settle();
          expect(
            engine.log.where((l) => l.startsWith('join')).length,
            joinsBefore,
          );
          expect(bloc.state.status, RealCallStatus.active);
        },
      );

      test(
        'ack without publisherUid still follows the normal ringing path',
        () async {
          bloc.add(const RealCallRequested(_partner));
          await _settle();
          // No publisherUid in the ack — real-partner path.
          transport.acks.single({
            'call': {'_id': 'call1'},
            'channel': 'call1',
            'token': 'agora-token',
          });
          await _settle();
          expect(bloc.state.status, RealCallStatus.ringing);
          expect(bloc.state.publisherUid, isNull);
          expect(engine.log.where((l) => l.startsWith('join')), isEmpty);
        },
      );
    });
  });

  group('DiscoverVideoCallBloc: real call no-answer fallback', () {
    Future<DiscoverVideoCallBloc> bloc(_FakeDiscover repo) async {
      SharedPreferences.setMockInitialValues({'free_call_used': true});
      return DiscoverVideoCallBloc(
        repository: repo,
        freeCall: FreeCallRepository(
          prefs: await SharedPreferences.getInstance(),
        ),
      );
    }

    test(
      'no answer: the fallback video call, the real call is cancelled '
      'quietly, and ending it does not open the Continue Call dialog',
      () async {
        final repo = _FakeDiscover();
        final b = await bloc(repo);
        b.add(const DiscoverVideoCallRequested(_realPartner));
        await _settle();
        expect(b.state.realCall, _realPartner);
        b.add(const DiscoverVideoCallFallbackRequested(_realPartner));
        await _settle();
        expect(b.state.realCall, isNull);
        expect(b.state.videoCall, _realPartner);
        expect(b.state.connectionErrorNotice, 0);
        expect(b.state.cancelRealCallNotice, isNot(0));
        // Home would dispatch this once the real-call bloc confirms: no
        // Continue Call dialog opens for the cancelled real call.
        b.add(const DiscoverRealCallFinished());
        await _settle();
        expect(b.state.continuePrompt, isNull);
        await b.close();
      },
    );
  });
}
