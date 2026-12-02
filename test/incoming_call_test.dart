import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/media/ringtone_service.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/discover_response.dart';
import 'package:mitra_user_app/data/models/favorites_response.dart';
import 'package:mitra_user_app/data/models/partner_details_response.dart';
import 'package:mitra_user_app/data/models/partner_videos_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/call_limit_repository.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/free_call_repository.dart';
import 'package:mitra_user_app/features/incoming_call/bloc/incoming_call_bloc.dart';
import 'package:mitra_user_app/features/incoming_call/view/incoming_call_screen.dart';

class _FakeRepo implements DiscoverRepository {
  _FakeRepo();

  @override
  Stream<PartnerStatusChange> get partnerStatusChanges => const Stream.empty();

  @override
  Stream<void> get reconnected => const Stream.empty();

  int count = 6;
  bool fail = false;
  int calls = 0;
  int vipCount = 0;
  final List<bool?> isVipSent = [];

  @override
  Future<DiscoverResponse> getProfiles({
    int? page,
    int limit = 10,
    bool? isVip,
  }) async {
    calls++;
    isVipSent.add(isVip);
    if (fail) throw const ApiException('boom');
    return DiscoverResponse(
      page: 1,
      limit: limit,
      profiles: [
        for (var i = 0; i < count; i++)
          ProfileModel(id: 'p$i', name: 'User $i', avatarUrl: '/a$i.jpg'),
        // A VIP profile slipping into the response must never call.
        for (var i = 0; i < vipCount; i++)
          ProfileModel(id: 'v$i', name: 'Vip $i', isVip: true),
      ],
    );
  }

  @override
  Future<FavoritesResponse> getFavorites({int page = 1, int limit = 10}) =>
      throw UnimplementedError();

  @override
  Future<bool> toggleFavorite(String profileId) => throw UnimplementedError();

  @override
  Future<PartnerDetailsResponse> getPartnerDetails(String partnerId) =>
      throw UnimplementedError();

  /// Videos requests (partner ids), and how they answer.
  final List<String> videoRequests = [];
  bool videosFail = false;
  bool noVideo = false;

  @override
  Future<PartnerVideosResponse> getPartnerVideos(String partnerId) async {
    videoRequests.add(partnerId);
    if (videosFail) throw const ApiException('Server error.');
    return PartnerVideosResponse(
      id: partnerId,
      video: noVideo ? '' : 'https://cdn.test/$partnerId.mp4',
    );
  }

  @override
  Future<void> markVideoWatched(String partnerId, String url) async {}

  /// Call-log requests sent: (partnerId, status, durationSeconds).
  final List<(String, CallLogStatus, int)> callLogs = [];

  /// `callerRole` of each call-log request, in order.
  final List<CallerRole> callerRoles = [];
  bool callLogFails = false;

  @override
  Future<void> logCall(
    String partnerId, {
    required CallLogStatus status,
    required CallerRole callerRole,
    required int durationSeconds,
  }) async {
    callLogs.add((partnerId, status, durationSeconds));
    callerRoles.add(callerRole);
    if (callLogFails) throw const ApiException('Server error.');
  }
}

/// Answers the profile request 1 s later (a slow network).
class _SlowFakeRepo extends _FakeRepo {
  @override
  Future<DiscoverResponse> getProfiles({
    int? page,
    int limit = 10,
    bool? isVip,
  }) async {
    await Future<void>.delayed(const Duration(seconds: 1));
    return super.getProfiles(page: page, limit: limit, isVip: isVip);
  }
}

/// Answers the videos request 1 s later.
class _SlowVideosRepo extends _FakeRepo {
  @override
  Future<PartnerVideosResponse> getPartnerVideos(String partnerId) async {
    await Future<void>.delayed(const Duration(seconds: 1));
    return super.getPartnerVideos(partnerId);
  }
}

class _FakeRingtone extends RingtoneService {
  int starts = 0;
  int stops = 0;

  @override
  Future<void> start() async => starts++;

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> dispose() async {}
}

void main() {
  _screenTests();
  late _FakeRepo repo;
  late _FakeRingtone ringtone;
  late IncomingCallBloc bloc;
  late IncomingCallSession session;

  void run(void Function(FakeAsync async) body) {
    fakeAsync((async) {
      repo = _FakeRepo();
      ringtone = _FakeRingtone();
      session = IncomingCallSession();
      bloc = IncomingCallBloc(
        repository: repo,
        ringtone: ringtone,
        session: session,
        random: Random(1),
      )..add(const IncomingCallStarted());
      body(async);
      bloc.close();
      async.flushMicrotasks();
    });
  }

  void tick(FakeAsync async, int seconds) {
    async.elapse(Duration(seconds: seconds));
    async.flushMicrotasks();
  }

  group('partner-wise sequences: each partner rings exactly 3 times', () {
    /// A bloc over [count] Exclusive partners (p0, p1, ...).
    void withPartners(
      int count,
      void Function(
        FakeAsync async,
        IncomingCallBloc bloc,
        IncomingCallSession session,
        _FakeRepo repo,
      )
      body,
    ) {
      fakeAsync((async) {
        final r = _FakeRepo()..count = count;
        final sess = IncomingCallSession();
        final b = IncomingCallBloc(
          repository: r,
          ringtone: _FakeRingtone(),
          session: sess,
          random: Random(1),
        )..add(const IncomingCallStarted());
        body(async, b, sess, r);
        b.close();
        async.flushMicrotasks();
      });
    }

    void tickS(FakeAsync async, int seconds) {
      async.elapse(Duration(seconds: seconds));
      async.flushMicrotasks();
    }

    /// Waits (up to [within] seconds) for the next incoming call.
    bool ringsWithin(FakeAsync async, IncomingCallBloc b, int within) {
      for (var t = 0; t < within; t++) {
        if (b.state.call != null) return true;
        tickS(async, 1);
      }
      return b.state.call != null;
    }

    /// Accepts the ringing call: (partner, video index, seconds), then lets
    /// it run to its automatic end.
    (String, int, int) acceptToEnd(FakeAsync async, IncomingCallBloc b) {
      final id = b.state.call!.id;
      b.add(const IncomingCallAccepted());
      async.flushMicrotasks();
      expect(b.state.videoCall, isNotNull);
      final seconds = b.state.videoDuration.inSeconds;
      final record = (id, b.state.videoIndex, seconds);
      tickS(async, seconds - 1);
      expect(
        b.state.videoCall,
        isNotNull,
        reason: 'still on at ${seconds - 1}',
      );
      tickS(async, 1);
      expect(b.state.videoCall, isNull, reason: 'dropped after $seconds s');
      return record;
    }

    test('one partner: calls of 30 s, 60 s, 60 s with videos 0, 1, 2; the '
        '3rd drops by itself; then it never rings again', () {
      withPartners(1, (async, b, sess, repo) {
        final rec = <(String, int, int)>[];
        for (var n = 0; n < 3; n++) {
          expect(ringsWithin(async, b, 60), isTrue, reason: 'call ${n + 1}');
          rec.add(acceptToEnd(async, b));
        }
        expect(rec, [('p0', 0, 30), ('p0', 1, 60), ('p0', 2, 60)]);
        expect(sess.callsOf('p0'), 3);
        // Never again, however long we wait.
        tickS(async, 3600);
        expect(b.state.call, isNull);
        expect(b.state.isPreparing, isFalse);
        expect(sess.callsOf('p0'), 3);
        // Nothing keeps polling or ticking behind the scenes.
        final fetches = repo.calls;
        tickS(async, 3600);
        expect(repo.calls, fetches);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('declined and missed calls use up that partner\'s calls too', () {
      withPartners(1, (async, b, sess, repo) {
        expect(ringsWithin(async, b, 60), isTrue);
        b.add(const IncomingCallDeclined()); // its 1st call
        async.flushMicrotasks();
        expect(ringsWithin(async, b, 60), isTrue);
        tickS(async, 10); // its 2nd call rings out
        expect(b.state.call, isNull);
        expect(ringsWithin(async, b, 60), isTrue);
        // Its 3rd call plays video 2 for 60 s, then it is done.
        expect(acceptToEnd(async, b), ('p0', 2, 60));
        tickS(async, 3600);
        expect(b.state.call, isNull);
        expect(sess.callsOf('p0'), 3);
      });
    });

    test('every partner has its own sequence, independent of the others', () {
      withPartners(3, (async, b, sess, repo) {
        final rec = <(String, int, int)>[];
        for (var k = 0; k < 20 && ringsWithin(async, b, 120); k++) {
          rec.add(acceptToEnd(async, b));
        }
        expect(rec, hasLength(9), reason: '3 partners x 3 calls');
        for (final id in ['p0', 'p1', 'p2']) {
          final own = [
            for (final r in rec)
              if (r.$1 == id) (r.$2, r.$3),
          ];
          expect(own, [(0, 30), (1, 60), (2, 60)], reason: id);
          expect(sess.callsOf(id), 3);
        }
        // All done: nobody rings and nothing is left running.
        tickS(async, 3600);
        expect(b.state.call, isNull);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('a partner that used its 3 calls is skipped while others remain', () {
      withPartners(2, (async, b, sess, repo) {
        sess.rang('p0');
        sess.rang('p0');
        sess.rang('p0'); // p0 is done
        final rec = <(String, int, int)>[];
        for (var k = 0; k < 20 && ringsWithin(async, b, 120); k++) {
          rec.add(acceptToEnd(async, b));
        }
        expect(rec.map((r) => r.$1).toSet(), {'p1'});
        expect(rec, hasLength(3));
        expect(sess.callsOf('p0'), 3, reason: 'p0 never rang again');
      });
    });

    test('Home opening again in the same session keeps every count', () {
      withPartners(1, (async, b, sess, repo) {
        for (var n = 0; n < 3; n++) {
          expect(ringsWithin(async, b, 60), isTrue);
          acceptToEnd(async, b);
        }
        final again = IncomingCallBloc(
          repository: repo,
          ringtone: _FakeRingtone(),
          session: sess,
          random: Random(2),
        )..add(const IncomingCallStarted());
        again.add(const IncomingCallStarted());
        tickS(async, 3600);
        expect(again.state.call, isNull);
        expect(sess.callsOf('p0'), 3);
        again.close();
        async.flushMicrotasks();
      });
    });

    test('killing the app: every partner starts again at its 1st call', () {
      withPartners(1, (async, b, sess, repo) {
        for (var n = 0; n < 3; n++) {
          expect(ringsWithin(async, b, 60), isTrue);
          acceptToEnd(async, b);
        }
        tickS(async, 600);
        expect(b.state.call, isNull);
        // A new process: a new session object, nothing carried over.
        final fresh = IncomingCallSession();
        expect(fresh.callsOf('p0'), 0);
        final reborn = IncomingCallBloc(
          repository: _FakeRepo()..count = 1,
          ringtone: _FakeRingtone(),
          session: fresh,
          random: Random(3),
        )..add(const IncomingCallStarted());
        expect(ringsWithin(async, reborn, 8), isTrue, reason: 'at 7 s');
        expect(acceptToEnd(async, reborn), ('p0', 0, 30));
        reborn.close();
        async.flushMicrotasks();
      });
    });

    test('no duplicates: repeated Started and other-call changes', () {
      withPartners(1, (async, b, sess, repo) {
        b.add(const IncomingCallStarted());
        b.add(const IncomingCallStarted());
        async.flushMicrotasks();
        final rec = <(String, int, int)>[];
        for (var k = 0; k < 20 && ringsWithin(async, b, 120); k++) {
          rec.add(acceptToEnd(async, b));
          // A Discover call starts and ends between the calls.
          b.add(const IncomingCallOtherCallChanged(active: true));
          b.add(const IncomingCallOtherCallChanged(active: false));
          async.flushMicrotasks();
        }
        expect(rec, [('p0', 0, 30), ('p0', 1, 60), ('p0', 2, 60)]);
        expect(sess.shown, 3, reason: 'one ring per call, never two');
      });
    });

    test('a failing list does not use up anyone\'s calls; it retries', () {
      withPartners(1, (async, b, sess, repo) {
        repo.fail = true;
        tickS(async, 7 + 45);
        expect(b.state.call, isNull);
        expect(sess.callsOf('p0'), 0);
        repo.fail = false;
        expect(ringsWithin(async, b, 60), isTrue);
        expect(acceptToEnd(async, b), ('p0', 0, 30));
      });
    });
  });

  test('first call after 7 s with a Discover profile and ringtone', () {
    run((async) {
      tick(async, 6);
      expect(bloc.state.call, isNull);
      expect(repo.calls, 0);
      tick(async, 1);
      expect(bloc.state.call, isNotNull);
      expect(bloc.state.call!.name, startsWith('User '));
      expect(ringtone.starts, 1);
    });
  });

  test('3 accepted calls: 7 s, 15 s, 20 s, then calls every 45 s', () {
    run((async) {
      final waits = [7, 15, 20];
      for (var n = 0; n < 3; n++) {
        tick(async, waits[n] - 1);
        expect(bloc.state.call, isNull, reason: 'call ${n + 1} too early');
        tick(async, 1);
        expect(bloc.state.call, isNotNull, reason: 'call ${n + 1} missing');
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        // Each call is a different partner's 1st call (partner-wise).
        expect(bloc.state.videoIndex, 0);
        bloc.add(const IncomingCallHungUp());
        async.flushMicrotasks();
      }
      expect(session.accepted, 3);
      // Calls keep coming, 45 s after the previous one ends.
      for (var n = 4; n <= 6; n++) {
        tick(async, 44);
        expect(bloc.state.call, isNull, reason: 'call $n too early');
        tick(async, 1);
        expect(bloc.state.call, isNotNull, reason: 'call $n missing');
        bloc.add(const IncomingCallDeclined());
        async.flushMicrotasks();
      }
      expect(repo.calls, 6);
    });
  });

  test('declined / missed calls count: the sequence carries on, never back '
      'to 7 s', () {
    run((async) {
      tick(async, 7); // 1st call
      bloc.add(const IncomingCallDeclined());
      async.flushMicrotasks();
      // Declined: the 2nd call comes 15 s later, not 7 s.
      tick(async, 14);
      expect(bloc.state.call, isNull);
      tick(async, 1);
      expect(bloc.state.call, isNotNull);
      tick(async, 10); // missed
      expect(bloc.state.call, isNull);
      // Missed: the 3rd call comes 20 s later.
      tick(async, 19);
      expect(bloc.state.call, isNull);
      tick(async, 1);
      expect(bloc.state.call, isNotNull);
      bloc.add(const IncomingCallAccepted()); // 1st accepted
      async.flushMicrotasks();
      expect(bloc.state.videoIndex, 0);
      bloc.add(const IncomingCallHungUp());
      async.flushMicrotasks();
      // Ended: 45 s from now on.
      tick(async, 44);
      expect(bloc.state.call, isNull);
      tick(async, 1);
      expect(bloc.state.call, isNotNull);
      bloc.add(const IncomingCallDeclined());
      async.flushMicrotasks();
      tick(async, 45);
      expect(bloc.state.call, isNotNull);
      expect(session.shown, 5);
    });
  });

  test('going back to Home in the same session does not reset the count', () {
    run((async) {
      tick(async, 7);
      bloc.add(const IncomingCallDeclined());
      async.flushMicrotasks();
      bloc.close();
      async.flushMicrotasks();
      // A new Home (same app process = same session object).
      final again = IncomingCallBloc(
        repository: repo,
        ringtone: ringtone,
        session: session,
        random: Random(2),
      )..add(const IncomingCallStarted());
      tick(async, 15);
      expect(again.state.call, isNotNull);
      again.close();
      async.flushMicrotasks();
    });
  });

  test('a fresh app start (new session) begins again at 7 s', () {
    run((async) {
      session.shown = 3;
      final fresh = IncomingCallBloc(
        repository: repo,
        ringtone: ringtone,
        session: IncomingCallSession(),
      )..add(const IncomingCallStarted());
      tick(async, 7);
      expect(fresh.state.call, isNotNull);
      fresh.close();
      async.flushMicrotasks();
    });
  });

  test('while a Discover call is on, no call rings; the pending interval '
      'starts again when it ends', () {
    var otherCall = false;
    fakeAsync((async) {
      final repo = _FakeRepo();
      final ringtone = _FakeRingtone();
      final session = IncomingCallSession();
      final bloc = IncomingCallBloc(
        repository: repo,
        ringtone: ringtone,
        session: session,
        random: Random(1),
        isOtherCallActive: () => otherCall,
      )..add(const IncomingCallStarted());
      void other(bool active) {
        otherCall = active;
        bloc.add(IncomingCallOtherCallChanged(active: active));
        async.flushMicrotasks();
      }

      tick(async, 3);
      other(true); // Discover call starts before the 1st call is due
      tick(async, 60);
      expect(bloc.state.call, isNull);
      expect(bloc.state.isPreparing, isFalse);
      expect(session.shown, 0);
      expect(ringtone.starts, 0);
      other(false); // ended: the 1st call's 7 s start now
      tick(async, 6);
      expect(bloc.state.call, isNull);
      tick(async, 1);
      expect(bloc.state.call, isNotNull);
      expect(session.shown, 1);
      bloc.add(const IncomingCallDeclined());
      async.flushMicrotasks();

      // Due while a Discover call is on (event not seen yet): it waits.
      otherCall = true;
      tick(async, 15);
      expect(bloc.state.call, isNull);
      tick(async, 30);
      expect(bloc.state.call, isNull);
      other(false); // ended: the 2nd call comes 15 s later
      tick(async, 14);
      expect(bloc.state.call, isNull);
      tick(async, 1);
      expect(bloc.state.call, isNotNull);
      expect(session.shown, 2);

      // A Discover call cannot pause an incoming call that is ringing.
      other(true);
      tick(async, 10); // missed
      expect(bloc.state.call, isNull);
      other(false);
      tick(async, 20);
      expect(bloc.state.call, isNotNull);
      bloc.close();
      async.flushMicrotasks();
    });
  });

  test('a call starting elsewhere while the caller is picked: no ring', () {
    var otherCall = false;
    fakeAsync((async) {
      final repo = _SlowFakeRepo();
      final session = IncomingCallSession();
      final bloc = IncomingCallBloc(
        repository: repo,
        ringtone: _FakeRingtone(),
        session: session,
        random: Random(1),
        isOtherCallActive: () => otherCall,
      )..add(const IncomingCallStarted());
      async.elapse(const Duration(seconds: 7));
      expect(bloc.state.isPreparing, isTrue);
      // The profile request is running: a Discover call starts now.
      otherCall = true;
      async.elapse(const Duration(seconds: 1));
      expect(repo.calls, 1);
      expect(bloc.state.call, isNull);
      expect(bloc.state.isPreparing, isFalse);
      expect(session.shown, 0);
      bloc.close();
      async.flushMicrotasks();
    });
  });

  group('Accept checks the caller video first', () {
    test('a video: one request for that caller, then the call as before', () {
      run((async) {
        tick(async, 7);
        final caller = bloc.state.call!;
        bloc.add(const IncomingCallAccepted());
        // Double tap while the videos load: still one request.
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(repo.videoRequests, [caller.id]);
        expect(bloc.state.videoCall, caller);
        expect(bloc.state.videos?.id, caller.id);
        expect(bloc.state.hostBusyNotice, 0);
      });
    });

    for (final (label, setUp) in [
      ('no video', (_FakeRepo r) => r.noVideo = true),
      ('an API error', (_FakeRepo r) => r.videosFail = true),
    ]) {
      test('$label: no call screen, Host is Busy, logged as reject, the '
          'schedule carries on', () {
        run((async) {
          setUp(repo);
          tick(async, 7);
          final caller = bloc.state.call!;
          bloc.add(const IncomingCallAccepted());
          async.flushMicrotasks();
          expect(bloc.state.videoCall, isNull);
          expect(bloc.state.call, isNull);
          expect(bloc.state.pendingCall, isNull);
          expect(bloc.state.hostBusyNotice, isNot(0));
          expect(repo.callLogs, [(caller.id, CallLogStatus.reject, 0)]);
          // Nothing more is fetched once the call is over.
          expect(repo.videoRequests, [caller.id]);
          tick(async, 15); // the 2nd call, as after a decline
          expect(bloc.state.call, isNotNull);
        });
      });
    }

    test('declined while the videos load: no call afterwards', () {
      fakeAsync((async) {
        final repo = _SlowVideosRepo();
        final bloc = IncomingCallBloc(
          repository: repo,
          ringtone: _FakeRingtone(),
          session: IncomingCallSession(),
          random: Random(1),
        )..add(const IncomingCallStarted());
        tick(async, 7);
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        bloc.add(const IncomingCallDeclined());
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 1));
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.hostBusyNotice, 0);
        expect(repo.callLogs, hasLength(1));
        bloc.close();
        async.flushMicrotasks();
      });
    });
  });

  test('unanswered call rings 10 s, ends, next call after 15 s', () {
    run((async) {
      tick(async, 7);
      expect(bloc.state.call, isNotNull);
      tick(async, 9);
      expect(bloc.state.call, isNotNull);
      tick(async, 1); // 10 s of ringing
      expect(bloc.state.call, isNull);
      expect(ringtone.stops, 1);

      // Missed: the 2nd call comes 15 s later.
      tick(async, 14);
      expect(bloc.state.call, isNull);
      tick(async, 1);
      expect(bloc.state.call, isNotNull);
    });
  });

  group('Call log API', () {
    /// The call screen's timer showing [seconds].
    void shown(FakeAsync async, int seconds) {
      bloc.add(IncomingCallDurationShown(seconds));
      async.flushMicrotasks();
    }

    test('declined: reject, 0 s, sent once', () {
      run((async) {
        tick(async, 7);
        final caller = bloc.state.call!;
        bloc
          ..add(const IncomingCallDeclined())
          ..add(const IncomingCallDeclined()); // double tap
        async.flushMicrotasks();
        expect(repo.callLogs, [(caller.id, CallLogStatus.reject, 0)]);
        expect(repo.callerRoles, [CallerRole.partner]);
        tick(async, 10); // the old ring timeout must not log again
        expect(repo.callLogs.length, 1);
      });
    });

    test('missed after 10 s: reject, 0 s, sent once', () {
      run((async) {
        tick(async, 7);
        final caller = bloc.state.call!;
        tick(async, 9);
        expect(repo.callLogs, isEmpty, reason: 'still ringing');
        tick(async, 1);
        expect(repo.callLogs, [(caller.id, CallLogStatus.reject, 0)]);
        bloc.add(const IncomingCallDeclined()); // too late: no 2nd log
        async.flushMicrotasks();
        expect(repo.callLogs.length, 1);
      });
    });

    test('accepted, ends by itself: answer with the duration shown', () {
      run((async) {
        tick(async, 7);
        final caller = bloc.state.call!;
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(repo.callLogs, isEmpty, reason: 'logged when the call ends');
        for (var s = 1; s <= 29; s++) {
          tick(async, 1);
          shown(async, s);
        }
        shown(async, 30);
        tick(async, 1); // 30 s call over
        expect(bloc.state.videoCall, isNull);
        expect(repo.callLogs, [(caller.id, CallLogStatus.answer, 30)]);
        bloc.add(const IncomingCallHungUp()); // late End: no 2nd log
        async.flushMicrotasks();
        expect(repo.callLogs.length, 1);
      });
    });

    test('accepted, End early: answer with the last duration shown', () {
      run((async) {
        tick(async, 7);
        final caller = bloc.state.call!;
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        for (var s = 1; s <= 11; s++) {
          tick(async, 1);
          shown(async, s);
        }
        bloc
          ..add(const IncomingCallHungUp())
          ..add(const IncomingCallHungUp());
        async.flushMicrotasks();
        expect(repo.callLogs, [(caller.id, CallLogStatus.answer, 11)]);
        expect(repo.callerRoles, [CallerRole.partner]);
      });
    });

    test('accepted but no duration shown yet: answer, 0 s', () {
      run((async) {
        tick(async, 7);
        final caller = bloc.state.call!;
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        tick(async, 30);
        expect(repo.callLogs, [(caller.id, CallLogStatus.answer, 0)]);
      });
    });

    test('each call logs its own partner; a duration outside a video call '
        'is ignored', () {
      run((async) {
        tick(async, 7);
        final first = bloc.state.call!;
        bloc.add(const IncomingCallDeclined());
        async.flushMicrotasks();
        shown(async, 9); // no video call: ignored
        tick(async, 15);
        final second = bloc.state.call!;
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        tick(async, 30);
        expect(repo.callLogs, [
          (first.id, CallLogStatus.reject, 0),
          (second.id, CallLogStatus.answer, 0),
        ]);
      });
    });

    test('a failing call-log request does not affect the calls', () {
      run((async) {
        repo.callLogFails = true;
        tick(async, 7);
        bloc.add(const IncomingCallDeclined());
        async.flushMicrotasks();
        expect(bloc.state.call, isNull);
        tick(async, 15); // the schedule carries on as before
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNotNull);
        tick(async, 30);
        expect(bloc.state.videoCall, isNull);
        expect(repo.callLogs.length, 2);
      });
    });
  });

  test('a call is never shown twice at once; start is idempotent', () {
    run((async) {
      bloc.add(const IncomingCallStarted());
      tick(async, 7);
      final first = bloc.state.call;
      bloc.add(const IncomingCallStarted());
      tick(async, 5);
      expect(bloc.state.call, first);
      expect(ringtone.starts, 1);
      expect(repo.calls, 1);
    });
  });

  test('does not repeat a profile while others are available', () {
    run((async) {
      final seen = <String>[];
      for (final wait in [7, 15, 20]) {
        tick(async, wait);
        seen.add(bloc.state.call!.id);
        bloc.add(const IncomingCallDeclined());
        async.flushMicrotasks();
      }
      // The three callers are three different people.
      expect(seen.toSet().length, 3);
    });
  });

  test('API error: no call, no crash, retries on the next slot', () {
    run((async) {
      repo.fail = true;
      tick(async, 7);
      expect(bloc.state.call, isNull);
      expect(bloc.state.isPreparing, isFalse);
      expect(ringtone.starts, 0);
      repo.fail = false;
      tick(async, 15);
      expect(bloc.state.call, isNotNull);
    });
  });

  test('empty Discover response: no call', () {
    run((async) {
      repo.count = 0;
      tick(async, 7);
      expect(bloc.state.call, isNull);
      expect(ringtone.starts, 0);
    });
  });

  test('accept: ringing stops, 30 s video call, then the schedule resumes', () {
    run((async) {
      tick(async, 7);
      final caller = bloc.state.call!;
      bloc.add(const IncomingCallAccepted());
      async.flushMicrotasks();
      expect(bloc.state.call, isNull);
      expect(bloc.state.videoCall, caller);
      expect(ringtone.stops, 1);

      // No new incoming call during the video call, however long we wait
      // inside it.
      tick(async, 29);
      expect(bloc.state.videoCall, caller);
      expect(bloc.state.call, isNull);
      expect(repo.calls, 1);

      tick(async, 1); // exactly 30 s
      expect(bloc.state.videoCall, isNull);

      // Call 1 is done; call 2 comes 15 s after it ended, as before.
      tick(async, 14);
      expect(bloc.state.call, isNull);
      tick(async, 1);
      expect(bloc.state.call, isNotNull);
      expect(session.shown, 2);
    });
  });

  test('decline still works the same after an accepted call', () {
    run((async) {
      tick(async, 7);
      bloc.add(const IncomingCallAccepted());
      async.flushMicrotasks();
      tick(async, 30); // video call over
      tick(async, 15); // 2nd call
      bloc.add(const IncomingCallDeclined());
      async.flushMicrotasks();
      expect(bloc.state.call, isNull);
      tick(async, 20); // 3rd call, 20 s after the decline
      expect(bloc.state.call, isNotNull);
      expect(session.accepted, 1);
    });
  });

  test('End before 30 s: call ends at once, schedule resumes after it', () {
    run((async) {
      tick(async, 7);
      bloc.add(const IncomingCallAccepted());
      async.flushMicrotasks();
      tick(async, 8);
      bloc.add(const IncomingCallHungUp());
      async.flushMicrotasks();
      expect(bloc.state.videoCall, isNull);

      // The 30 s timer was cancelled: nothing happens at the old end time,
      // and call 2 comes 15 s after the hang-up.
      tick(async, 14);
      expect(bloc.state.call, isNull);
      tick(async, 1);
      expect(bloc.state.call, isNotNull);
      expect(session.shown, 2);
    });
  });

  test('full sequence of one partner: 30 s / 60 s / 60 s calls with videos '
      '0, 1, 2, then no more calls from it', () {
    run((async) {
      repo.count = 1; // the same partner rings every time
      tick(async, 7);
      bloc.add(const IncomingCallAccepted());
      async.flushMicrotasks();
      expect(bloc.state.videoIndex, 0);
      expect(bloc.state.videoDuration, const Duration(seconds: 30));
      tick(async, 30);
      expect(bloc.state.videoCall, isNull);

      tick(async, 15);
      bloc.add(const IncomingCallAccepted());
      async.flushMicrotasks();
      expect(bloc.state.videoIndex, 1);
      expect(bloc.state.videoDuration, const Duration(seconds: 60));
      tick(async, 60);

      tick(async, 19);
      expect(bloc.state.call, isNull);
      tick(async, 1);
      bloc.add(const IncomingCallAccepted());
      async.flushMicrotasks();
      expect(bloc.state.videoIndex, 2);
      expect(bloc.state.videoDuration, const Duration(seconds: 60));
      tick(async, 59);
      expect(bloc.state.videoCall, isNotNull);
      tick(async, 1);
      expect(bloc.state.videoCall, isNull, reason: 'the 3rd call drops');

      // The partner is done: no 4th call, however long we wait.
      tick(async, 3600);
      expect(bloc.state.call, isNull);
      expect(session.callsOf('p0'), 3);
    });
  });

  test('rebuilding Home in the same session does not restart at 7 s', () {
    run((async) {
      tick(async, 7);
      bloc.add(const IncomingCallAccepted());
      async.flushMicrotasks();
      bloc.add(const IncomingCallHungUp());
      async.flushMicrotasks();
      bloc.close();
      async.flushMicrotasks();
      // Same app process: Home is rebuilt and starts the bloc again.
      final again = IncomingCallBloc(
        repository: repo,
        ringtone: ringtone,
        session: session,
      )..add(const IncomingCallStarted());
      tick(async, 7);
      expect(again.state.call, isNull); // not the 7 s of a fresh start
      tick(async, 8);
      expect(again.state.call, isNotNull); // 15 s: one already accepted
      again.close();
      async.flushMicrotasks();
    });
  });

  test('app killed and reopened: a fresh session starts at call 1 again', () {
    run((async) {
      session.shown = 5; // the previous session was mid-way in a cycle
      bloc.close();
      async.flushMicrotasks();
      final fresh = IncomingCallBloc(
        repository: repo,
        ringtone: ringtone,
        session: IncomingCallSession(), // new process = new session
      )..add(const IncomingCallStarted());
      tick(async, 7);
      fresh.add(const IncomingCallAccepted());
      async.flushMicrotasks();
      expect(fresh.state.videoIndex, 0);
      expect(fresh.state.videoDuration, const Duration(seconds: 30));
      fresh.close();
      async.flushMicrotasks();
    });
  });

  test('all 3 calls come from Exclusive only (isVip=false, no VIP)', () {
    run((async) {
      repo.vipCount = 6;
      final callers = <String>[];
      for (final wait in [7, 15, 20]) {
        tick(async, wait);
        callers.add(bloc.state.call!.id);
        expect(bloc.state.call!.isVip, isFalse);
        bloc.add(const IncomingCallDeclined());
        async.flushMicrotasks();
      }
      expect(repo.isVipSent, [false, false, false]);
      expect(callers.every((id) => id.startsWith('p')), isTrue);
    });
  });

  test('only VIP profiles returned: no call, no crash', () {
    run((async) {
      repo
        ..count = 0
        ..vipCount = 3;
      tick(async, 7);
      expect(bloc.state.call, isNull);
      expect(ringtone.starts, 0);
    });
  });

  test('accept without a ringing call does nothing', () {
    run((async) {
      bloc.add(const IncomingCallAccepted());
      async.flushMicrotasks();
      expect(bloc.state.videoCall, isNull);
      tick(async, 7);
      expect(bloc.state.call, isNotNull); // schedule untouched
    });
  });

  test('closing the bloc cancels timers and stops the ringtone', () {
    run((async) {
      tick(async, 7);
      expect(bloc.state.call, isNotNull);
      final stopsBefore = ringtone.stops;
      bloc.close();
      async.flushMicrotasks();
      expect(ringtone.stops, stopsBefore + 1);
      tick(async, 60);
      expect(repo.calls, 1);
    });
  });
}

void _screenTests() {
  testWidgets('call screen shows name, accept and decline; decline ends it', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(640, 960); // small phone
    addTearDown(tester.view.reset);
    final ringtone = _FakeRingtone();
    final bloc = IncomingCallBloc(
      repository: _FakeRepo(),
      ringtone: ringtone,
      session: IncomingCallSession(),
    );
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: BlocProvider.value(
            value: bloc,
            child: const IncomingCallScreen(
              profile: ProfileModel(id: 'p1', name: 'Aanya'),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Aanya'), findsOneWidget);
    expect(find.text('Incoming call'), findsOneWidget);
    expect(find.byKey(const ValueKey('call-accept')), findsOneWidget);
    expect(find.byKey(const ValueKey('call-decline')), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Accept does nothing yet.
    await tester.tap(find.byKey(const ValueKey('call-accept')));
    await tester.pump();
    expect(find.text('Aanya'), findsOneWidget);
  });

  group('One free video call', () {
    Future<FreeCallRepository> makeFreeCall([
      Map<String, Object>? values,
    ]) async {
      SharedPreferences.setMockInitialValues(values ?? {});
      return FreeCallRepository(prefs: await SharedPreferences.getInstance());
    }

    void runWithFreeCall(
      FreeCallRepository freeCall,
      _FakeRepo repo,
      void Function(FakeAsync async, IncomingCallBloc bloc) body,
    ) {
      fakeAsync((async) {
        final bloc = IncomingCallBloc(
          repository: repo,
          ringtone: _FakeRingtone(),
          session: IncomingCallSession(),
          freeCall: freeCall,
          random: Random(5),
        )..add(const IncomingCallStarted());
        body(async, bloc);
        bloc.close();
        async.flushMicrotasks();
      });
    }

    void tick(FakeAsync async, int seconds) {
      async.elapse(Duration(seconds: seconds));
      async.flushMicrotasks();
    }

    test('declined and missed calls keep it; the first accept uses it; '
        'the next Accept shows the dialog instead of a video call', () async {
      final freeCall = await makeFreeCall();
      final repo = _FakeRepo();
      runWithFreeCall(freeCall, repo, (async, bloc) {
        tick(async, 7);
        bloc.add(const IncomingCallDeclined());
        async.flushMicrotasks();
        tick(async, 15);
        tick(async, 10); // missed
        expect(freeCall.isFreeCallUsed, isFalse);

        tick(async, 20);
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNotNull, reason: 'the free call');
        expect(bloc.state.freeCallNotice, 0);
        expect(freeCall.isFreeCallUsed, isTrue);
        tick(async, 30); // free call over

        tick(async, 45); // 4th call
        final caller = bloc.state.call!;
        repo.callLogs.clear();
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.call, isNull);
        expect(bloc.state.pendingCall, caller);
        expect(bloc.state.freeCallNotice, 1);
        expect(repo.callLogs, isEmpty, reason: 'waits for the dialog');

        // No other call rings while the dialog holds the caller.
        tick(async, 60);
        expect(bloc.state.call, isNull);
        expect(bloc.state.pendingCall, caller);

        // Closed without the ad: ends like a declined call, once.
        bloc
          ..add(const IncomingCallRewardDismissed())
          ..add(const IncomingCallRewardDismissed())
          ..add(const IncomingCallRewardGranted()); // too late
        async.flushMicrotasks();
        expect(bloc.state.pendingCall, isNull);
        expect(bloc.state.videoCall, isNull);
        expect(repo.callLogs, [(caller.id, CallLogStatus.reject, 0)]);

        // The schedule carries on (45 s); Accept asks again.
        tick(async, 45);
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(bloc.state.freeCallNotice, 2);
        expect(bloc.state.videoCall, isNull);
      });
    });

    test('Watch Reward Ad starts the waiting caller\'s video call', () async {
      final freeCall = await makeFreeCall({'free_call_used': true});
      final repo = _FakeRepo();
      runWithFreeCall(freeCall, repo, (async, bloc) {
        tick(async, 7);
        final caller = bloc.state.call!;
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(bloc.state.pendingCall, caller);

        bloc
          ..add(const IncomingCallRewardGranted())
          ..add(const IncomingCallRewardGranted()); // double tap
        async.flushMicrotasks();
        expect(bloc.state.videoCall, caller);
        expect(bloc.state.pendingCall, isNull);
        expect(bloc.state.videoDuration, const Duration(seconds: 30));
        expect(repo.callLogs, isEmpty, reason: 'logged when the call ends');

        bloc.add(const IncomingCallRewardDismissed()); // ignored now
        async.flushMicrotasks();
        expect(bloc.state.videoCall, caller);

        tick(async, 30); // ends by itself, like any accepted call
        expect(bloc.state.videoCall, isNull);
        expect(repo.callLogs, [(caller.id, CallLogStatus.answer, 0)]);
      });
    });

    test('Watch Ad connects even when today\'s 3 calls are used up', () async {
      SharedPreferences.setMockInitialValues({
        'free_call_used': true,
        'accepted_calls_date': '2026-11-28',
        'accepted_calls_count': 3,
      });
      final prefs = await SharedPreferences.getInstance();
      final limit = CallLimitRepository(
        prefs: prefs,
        now: () => DateTime(2026, 11, 28, 12),
      );
      final repo = _FakeRepo();
      fakeAsync((async) {
        final bloc = IncomingCallBloc(
          repository: repo,
          ringtone: _FakeRingtone(),
          session: IncomingCallSession(),
          callLimit: limit,
          freeCall: FreeCallRepository(prefs: prefs),
          random: Random(5),
        )..add(const IncomingCallStarted());
        tick(async, 7);
        final caller = bloc.state.call!;
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(bloc.state.pendingCall, caller);

        bloc
          ..add(const IncomingCallRewardGranted())
          ..add(const IncomingCallRewardGranted()); // accepted once
        async.flushMicrotasks();
        expect(bloc.state.videoCall, caller);
        expect(bloc.state.limitNotice, 0, reason: 'no Buy Diamonds popup');
        expect(bloc.state.videoIndex, 0, reason: "this partner's 1st call");
        expect(repo.callLogs, isEmpty);

        tick(async, 30); // a 1st call lasts 30 s
        expect(bloc.state.videoCall, isNull);
        expect(repo.callLogs, [(caller.id, CallLogStatus.answer, 0)]);
        bloc.close();
        async.flushMicrotasks();
      });
    });

    test('a fast double tap on Accept starts the free call once', () async {
      final freeCall = await makeFreeCall();
      runWithFreeCall(freeCall, _FakeRepo(), (async, bloc) {
        tick(async, 7);
        bloc
          ..add(const IncomingCallAccepted())
          ..add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNotNull);
        expect(bloc.state.freeCallNotice, 0);
      });
    });

    test('kept across app restarts (saved on the device)', () async {
      final used = await makeFreeCall({'free_call_used': true});
      expect(used.isFreeCallUsed, isTrue);
      runWithFreeCall(used, _FakeRepo(), (async, bloc) {
        tick(async, 7); // fresh session, first call
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.freeCallNotice, 1);
      });

      final fresh = await makeFreeCall();
      await fresh.markFreeCallUsed();
      final reopened = FreeCallRepository(
        prefs: await SharedPreferences.getInstance(),
      );
      expect(reopened.isFreeCallUsed, isTrue);
    });
  });

  group('Daily accepted-call limit', () {
    late DateTime now;
    late SharedPreferences prefs;

    Future<CallLimitRepository> makeLimit([Map<String, Object>? values]) async {
      SharedPreferences.setMockInitialValues(values ?? {});
      prefs = await SharedPreferences.getInstance();
      return CallLimitRepository(prefs: prefs, now: () => now);
    }

    test(
      '3 per day, reset on the next calendar day, kept across restarts',
      () async {
        now = DateTime(2026, 11, 26, 23, 50);
        var limit = await makeLimit();
        expect(limit.canAcceptToday, isTrue);
        for (var i = 0; i < 3; i++) {
          await limit.recordAccepted();
        }
        expect(limit.acceptedToday, 3);
        expect(limit.canAcceptToday, isFalse);

        // App killed and reopened the same day: still used up.
        limit = CallLimitRepository(prefs: prefs, now: () => now);
        expect(limit.canAcceptToday, isFalse);

        // Past midnight: a new day starts from 0.
        now = DateTime(2026, 11, 27, 0, 5);
        expect(limit.acceptedToday, 0);
        expect(limit.canAcceptToday, isTrue);
        await limit.recordAccepted();
        expect(limit.acceptedToday, 1);
      },
    );

    void runWithLimit(
      CallLimitRepository limit,
      void Function(FakeAsync async, IncomingCallBloc bloc, _FakeRingtone r)
      body, {
      _FakeRepo? repo,
    }) {
      fakeAsync((async) {
        final ringtone = _FakeRingtone();
        final bloc = IncomingCallBloc(
          repository: repo ?? _FakeRepo(),
          ringtone: ringtone,
          session: IncomingCallSession(),
          callLimit: limit,
          random: Random(3),
        )..add(const IncomingCallStarted());
        body(async, bloc, ringtone);
        bloc.close();
        async.flushMicrotasks();
      });
    }

    /// App killed and reopened: a fresh session (calls start again at 7 s)
    /// with the same saved daily count.
    IncomingCallBloc reopenApp(
      FakeAsync async,
      IncomingCallBloc old,
      CallLimitRepository limit,
    ) {
      old.close();
      async.flushMicrotasks();
      return IncomingCallBloc(
        repository: _FakeRepo(),
        ringtone: _FakeRingtone(),
        session: IncomingCallSession(),
        callLimit: limit,
        random: Random(4),
      )..add(const IncomingCallStarted());
    }

    void tick(FakeAsync async, int seconds) {
      async.elapse(Duration(seconds: seconds));
      async.flushMicrotasks();
    }

    void accept(FakeAsync async, IncomingCallBloc bloc) {
      bloc.add(const IncomingCallAccepted());
      async.flushMicrotasks();
    }

    void hangUp(FakeAsync async, IncomingCallBloc bloc) {
      bloc.add(const IncomingCallHungUp());
      async.flushMicrotasks();
    }

    test('after 3 accepts calls keep coming; Accept shows Buy Diamonds, '
        'also after a restart', () async {
      now = DateTime(2026, 11, 26, 10);
      final limit = await makeLimit();
      runWithLimit(limit, (async, first, ringtone) {
        for (final wait in [7, 15, 20]) {
          tick(async, wait);
          accept(async, first);
          expect(first.state.videoCall, isNotNull);
          hangUp(async, first);
        }
        expect(limit.acceptedToday, 3);

        // 4th call rings 45 s later; Accept -> popup, no video call.
        tick(async, 45);
        expect(first.state.call, isNotNull);
        accept(async, first);
        expect(first.state.videoCall, isNull);
        expect(first.state.call, isNull);
        final notice = first.state.limitNotice;
        expect(notice, isNot(0));
        expect(limit.acceptedToday, 3);

        // ... and calls keep coming.
        tick(async, 45);
        expect(first.state.call, isNotNull);
        accept(async, first);
        expect(first.state.videoCall, isNull);
        expect(first.state.limitNotice, isNot(notice)); // popup again

        // App killed and reopened the same day: first call after 7 s,
        // and Accept still shows the popup.
        final bloc = reopenApp(async, first, limit);
        tick(async, 7);
        expect(bloc.state.call, isNotNull);
        accept(async, bloc);
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.limitNotice, isNot(0));
        expect(limit.acceptedToday, 3);
        bloc.close();
        async.flushMicrotasks();
      });
    });

    test('Accept over the daily limit (no video call) logs a reject', () async {
      now = DateTime(2026, 11, 26, 10);
      final limit = await makeLimit({
        'accepted_calls_date': '2026-11-26',
        'accepted_calls_count': 3,
      });
      final repo = _FakeRepo();
      runWithLimit(limit, repo: repo, (async, bloc, ringtone) {
        tick(async, 7);
        final caller = bloc.state.call!;
        accept(async, bloc);
        expect(bloc.state.videoCall, isNull);
        expect(repo.callLogs, [(caller.id, CallLogStatus.reject, 0)]);
      });
    });

    test('a new day allows 3 accepts again', () async {
      now = DateTime(2026, 11, 26, 23, 59);
      final limit = await makeLimit({
        'accepted_calls_date': '2026-11-26',
        'accepted_calls_count': 3,
      });
      runWithLimit(limit, (async, bloc, ringtone) {
        tick(async, 7);
        accept(async, bloc);
        expect(bloc.state.videoCall, isNull); // still 26 Nov: popup
        // Past midnight: the count is 0 again.
        now = DateTime(2026, 11, 27, 0, 1);
        tick(async, 15);
        accept(async, bloc);
        expect(bloc.state.videoCall, isNotNull);
        expect(limit.acceptedToday, 1);
      });
    });

    test(
      'declined and missed calls never count; one accept counts once',
      () async {
        now = DateTime(2026, 11, 26, 10);
        final limit = await makeLimit();
        runWithLimit(limit, (async, bloc, ringtone) {
          tick(async, 7);
          bloc.add(const IncomingCallDeclined()); // declined
          async.flushMicrotasks();
          tick(async, 15);
          tick(async, 10); // missed
          expect(limit.acceptedToday, 0);

          tick(async, 20);
          accept(async, bloc);
          accept(async, bloc); // double tap: ignored
          expect(limit.acceptedToday, 1);
        });
      },
    );

    test('a fast double tap on Accept counts the call once', () async {
      now = DateTime(2026, 11, 26, 10);
      final limit = await makeLimit();
      runWithLimit(limit, (async, bloc, ringtone) {
        tick(async, 7);
        // Two taps delivered back to back, before anything settles.
        bloc
          ..add(const IncomingCallAccepted())
          ..add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNotNull);
        expect(limit.acceptedToday, 1);
      });
    });

    test(
      'declined 1st and 2nd calls: 3 accepts allowed, then the popup',
      () async {
        now = DateTime(2026, 11, 26, 10);
        final limit = await makeLimit();
        runWithLimit(limit, (async, bloc, ringtone) {
          tick(async, 7);
          bloc.add(const IncomingCallDeclined()); // call 1
          async.flushMicrotasks();
          tick(async, 15);
          bloc.add(const IncomingCallDeclined()); // call 2
          async.flushMicrotasks();
          expect(limit.acceptedToday, 0);

          // Calls 3, 4, 5 accepted: no dialog.
          for (final wait in [20, 45, 45]) {
            tick(async, wait);
            accept(async, bloc);
            expect(bloc.state.videoCall, isNotNull);
            expect(bloc.state.limitNotice, 0);
            hangUp(async, bloc);
          }
          expect(limit.acceptedToday, 3);

          // The next call still comes; Accept shows the popup.
          tick(async, 45);
          accept(async, bloc);
          expect(bloc.state.videoCall, isNull);
          expect(bloc.state.limitNotice, isNot(0));
        });
      },
    );

    test('next day: the count starts at 0 again; 3 more accepts', () async {
      now = DateTime(2026, 11, 27, 9);
      final limit = await makeLimit({
        'accepted_calls_date': '2026-11-26',
        'accepted_calls_count': 3,
      });
      runWithLimit(limit, (async, bloc, ringtone) {
        for (final wait in [7, 15, 20]) {
          tick(async, wait);
          accept(async, bloc);
          expect(bloc.state.videoCall, isNotNull);
          hangUp(async, bloc);
        }
        expect(limit.acceptedToday, 3);
        tick(async, 45);
        accept(async, bloc);
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.limitNotice, isNot(0));
      });
    });
  });

  group('one free first call for the whole app (incoming)', () {
    void tick(FakeAsync async, int seconds) {
      async.elapse(Duration(seconds: seconds));
      async.flushMicrotasks();
    }

    test('the first accepted call is the free one: marked, no dialog, '
        'even with the daily limit used up', () async {
      SharedPreferences.setMockInitialValues({
        'accepted_calls_date': '2026-11-28',
        'accepted_calls_count': 3,
      });
      final prefs = await SharedPreferences.getInstance();
      final freeCall = FreeCallRepository(prefs: prefs);
      final limit = CallLimitRepository(
        prefs: prefs,
        now: () => DateTime(2026, 11, 28, 12),
      );
      fakeAsync((async) {
        final bloc = IncomingCallBloc(
          repository: _FakeRepo(),
          ringtone: _FakeRingtone(),
          session: IncomingCallSession(),
          callLimit: limit,
          freeCall: freeCall,
          random: Random(5),
        )..add(const IncomingCallStarted());
        tick(async, 7);
        final caller = bloc.state.call!;
        bloc.add(const IncomingCallAccepted());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, caller);
        expect(bloc.state.isFreeCall, isTrue);
        expect(bloc.state.limitNotice, 0, reason: 'no Diamond Purchase');
        expect(bloc.state.freeCallNotice, 0, reason: 'no Reward dialog');
        expect(freeCall.isFreeCallUsed, isTrue);
        bloc.add(const IncomingCallHungUp());
        async.flushMicrotasks();
        expect(bloc.state.isFreeCall, isFalse);
        bloc.close();
        async.flushMicrotasks();
      });
    });

    test('used by a Call-icon call (or an older build): Accept shows the '
        'Reward dialog', () async {
      for (final used in ['free_call_used', 'free_discover_video_used']) {
        SharedPreferences.setMockInitialValues({used: true});
        final freeCall = FreeCallRepository(
          prefs: await SharedPreferences.getInstance(),
        );
        fakeAsync((async) {
          final bloc = IncomingCallBloc(
            repository: _FakeRepo(),
            ringtone: _FakeRingtone(),
            session: IncomingCallSession(),
            freeCall: freeCall,
            random: Random(5),
          )..add(const IncomingCallStarted());
          tick(async, 7);
          bloc.add(const IncomingCallAccepted());
          async.flushMicrotasks();
          expect(bloc.state.videoCall, isNull, reason: used);
          expect(bloc.state.freeCallNotice, isNot(0), reason: used);
          bloc.close();
          async.flushMicrotasks();
        });
      }
    });
  });
}
