import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/call_eligibility_response.dart';
import 'package:mitra_user_app/data/models/discover_response.dart';
import 'package:mitra_user_app/data/models/partner_videos_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/free_call_repository.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_bloc.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_video_call_bloc.dart';

/// The videos API and the call log; everything else is unused.
class _FakeRepo extends Fake implements DiscoverRepository {
  /// Partner id -> video URL ('' = empty URL; missing = no video).
  final Map<String, String> videoUrls = {
    'a': 'https://cdn.test/a.mp4',
    'b': 'https://cdn.test/b.mp4',
  };
  bool videosFail = false;

  /// Discover batches: each call returns the next name prefix.
  int profileCalls = 0;
  bool profilesFail = false;

  @override
  Future<DiscoverResponse> getProfiles({
    int? page,
    int limit = 10,
    bool? isVip,
  }) async {
    final n = profileCalls++;
    if (profilesFail) throw const ApiException('Server error.');
    return DiscoverResponse(
      limit: limit,
      hasMore: true,
      profiles: [
        for (var i = 0; i < limit; i++)
          ProfileModel(id: 'r$n-$i', name: 'Batch $n #$i'),
      ],
    );
  }

  /// Answer with this id instead of the requested one.
  String? wrongId;
  final List<String> videoRequests = [];

  /// The server's own `video.index`; null (every test but the
  /// check-eligibility ones) answers with no index, so a call always ends
  /// at "the last index" (no Continue Call dialog).
  int? videoIndex;

  @override
  Future<PartnerVideosResponse> getPartnerVideos(String partnerId) async {
    videoRequests.add(partnerId);
    if (videosFail) throw const ApiException('Server error.');
    return PartnerVideosResponse(
      id: wrongId ?? partnerId,
      video: videoUrls[partnerId],
      index: videoIndex,
    );
  }

  final List<(String, CallLogStatus, int)> callLogs = [];

  /// `callerRole` of each call-log request, in order.
  final List<CallerRole> callerRoles = [];

  @override
  Future<void> logCall(
    String partnerId, {
    required CallLogStatus status,
    required CallerRole callerRole,
    required int durationSeconds,
  }) async {
    callLogs.add((partnerId, status, durationSeconds));
    callerRoles.add(callerRole);
  }

  /// Eligibility requests sent (partner ids), and how they answer.
  final List<String> eligibilityRequests = [];
  bool hasEnoughDiamonds = true;
  bool eligibilityFails = false;

  @override
  Future<CallEligibilityResponse> checkCallEligibility(
    String partnerId,
  ) async {
    eligibilityRequests.add(partnerId);
    if (eligibilityFails) throw const ApiException('Server error.');
    return CallEligibilityResponse(hasEnoughDiamonds: hasEnoughDiamonds);
  }
}

const _a = ProfileModel(id: 'a', name: 'Aanya');
const _vipA = ProfileModel(id: 'a', name: 'Aanya', isVip: true);
const _b = ProfileModel(id: 'b', name: 'Bela');

void main() {
  group('VIP partners need the confirmed VIP access', () {
    Future<DiscoverVideoCallBloc> bloc(
      _FakeRepo repo, {
      required bool Function()? unlocked,
    }) async {
      SharedPreferences.setMockInitialValues({'free_call_used': true});
      return DiscoverVideoCallBloc(
        repository: repo,
        freeCall: FreeCallRepository(
          prefs: await SharedPreferences.getInstance(),
        ),
        isVipUnlocked: unlocked,
      );
    }

    test('locked or still verifying: a VIP partner cannot be called', () async {
      final repo = _FakeRepo();
      final b = await bloc(repo, unlocked: () => false);
      b.add(const DiscoverVideoCallRequested(_vipA));
      await Future<void>.delayed(Duration.zero);
      expect(repo.videoRequests, isEmpty, reason: 'no API call, no call');
      expect(b.state.vipLockedNotice, 1);
      expect(b.state.isCallActive, isFalse);
      expect(b.state.accessNotice, 0);
      await b.close();
    });

    test('unlocked: the VIP partner is called as before', () async {
      final repo = _FakeRepo();
      final b = await bloc(repo, unlocked: () => true);
      b.add(const DiscoverVideoCallRequested(_vipA));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(repo.videoRequests, ['a']);
      expect(b.state.vipLockedNotice, 0);
      await b.close();
    });

    test('an Exclusive partner is never held back by the VIP lock', () async {
      final repo = _FakeRepo();
      final b = await bloc(repo, unlocked: () => false);
      b.add(const DiscoverVideoCallRequested(_a));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(repo.videoRequests, ['a']);
      expect(b.state.vipLockedNotice, 0);
      await b.close();
    });
  });

  late _FakeRepo repo;

  Future<FreeCallRepository> makeFreeCall([Map<String, Object>? values]) async {
    SharedPreferences.setMockInitialValues(values ?? {});
    return FreeCallRepository(prefs: await SharedPreferences.getInstance());
  }

  setUp(() => repo = _FakeRepo());

  test('first tap is free and plays the tapped partner; saved', () async {
    final freeCall = await makeFreeCall();
    fakeAsync((async) {
      final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
        ..add(const DiscoverVideoCallRequested(_a));
      async.flushMicrotasks();
      expect(bloc.state.videoCall, _a);
      expect(bloc.state.accessNotice, 0);
      expect(bloc.state.isFreeCall, isTrue);
      // The app's one free call (shared with incoming calls) is used.
      expect(freeCall.isFreeCallUsed, isTrue);
      bloc.close();
    });
  });

  test('after the free video: dialog, Watch Ad connects that partner, '
      'and every next tap asks again', () async {
    final freeCall = await makeFreeCall({'free_call_used': true});
    fakeAsync((async) {
      final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall);

      bloc.add(const DiscoverVideoCallRequested(_b));
      async.flushMicrotasks();
      expect(bloc.state.videoCall, isNull);
      expect(bloc.state.pendingProfile, _b);
      final firstNotice = bloc.state.accessNotice;
      expect(firstNotice, isNot(0));

      bloc.add(const DiscoverVideoCallAdWatched());
      async.flushMicrotasks();
      expect(bloc.state.videoCall, _b);
      expect(bloc.state.pendingProfile, isNull);

      bloc
        ..add(const DiscoverVideoCallDurationShown(12))
        ..add(const DiscoverVideoCallEnded());
      async.flushMicrotasks();
      expect(bloc.state.videoCall, isNull);
      expect(repo.callLogs, [('b', CallLogStatus.answer, 12)]);
      expect(bloc.state.callLogNotice, isNot(0));

      // Another partner: the dialog again, never the previous partner.
      bloc.add(const DiscoverVideoCallRequested(_a));
      async.flushMicrotasks();
      expect(bloc.state.pendingProfile, _a);
      expect(bloc.state.accessNotice, isNot(firstNotice));
      bloc.add(const DiscoverVideoCallAdWatched());
      async.flushMicrotasks();
      expect(bloc.state.videoCall, _a);
      bloc.close();
    });
  });

  test('closing the dialog without the ad connects nothing', () async {
    final freeCall = await makeFreeCall({'free_call_used': true});
    fakeAsync((async) {
      final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
        ..add(const DiscoverVideoCallRequested(_a));
      async.flushMicrotasks();
      bloc.add(const DiscoverVideoCallDialogDismissed());
      async.flushMicrotasks();
      expect(bloc.state.pendingProfile, isNull);
      expect(bloc.state.videoCall, isNull);
      // A late Watch Ad has nothing to connect.
      bloc.add(const DiscoverVideoCallAdWatched());
      async.flushMicrotasks();
      expect(bloc.state.videoCall, isNull);
      expect(repo.callLogs, isEmpty);
      bloc.close();
    });
  });

  test(
    'the call ends by itself after its duration and is logged once',
    () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        // A second tap during the call is ignored.
        bloc.add(const DiscoverVideoCallRequested(_b));
        async.flushMicrotasks();
        expect(bloc.state.videoCall, _a);
        bloc.add(const DiscoverVideoCallDurationShown(30));
        async.elapse(const Duration(seconds: 30));
        expect(bloc.state.videoCall, isNull);
        bloc.add(const DiscoverVideoCallEnded());
        async.flushMicrotasks();
        expect(repo.callLogs, [('a', CallLogStatus.answer, 30)]);
        expect(repo.callerRoles, [CallerRole.user]);
        bloc.close();
      });
    },
  );

  group('the videos API is checked on every tap', () {
    DiscoverVideoCallBloc busyCase(
      FakeAsync async,
      FreeCallRepository freeCall,
    ) {
      final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
        ..add(const DiscoverVideoCallRequested(_a));
      async.flushMicrotasks();
      return bloc;
    }

    void expectBusy(DiscoverVideoCallBloc bloc, FreeCallRepository free) {
      expect(bloc.state.busyNotice, isNot(0));
      // Discover is refreshed after the dialog.
      expect(bloc.state.discoverRefreshNotice, isNot(0));
      expect(bloc.state.videoCall, isNull);
      expect(bloc.state.pendingProfile, isNull);
      expect(bloc.state.checkingProfile, isNull);
      expect(bloc.state.accessNotice, 0);
      // The free video is not used up by a host without a video.
      expect(free.isFreeCallUsed, isFalse);
    }

    test('no video -> Host is Busy', () async {
      final freeCall = await makeFreeCall();
      repo.videoUrls.remove('a');
      fakeAsync((async) {
        final bloc = busyCase(async, freeCall);
        expectBusy(bloc, freeCall);
        bloc.close();
      });
    });

    test('empty URL -> Host is Busy', () async {
      final freeCall = await makeFreeCall();
      repo.videoUrls['a'] = '  ';
      fakeAsync((async) {
        final bloc = busyCase(async, freeCall);
        expectBusy(bloc, freeCall);
        bloc.close();
      });
    });

    test('failed request -> Host is Busy', () async {
      final freeCall = await makeFreeCall();
      repo.videosFail = true;
      fakeAsync((async) {
        final bloc = busyCase(async, freeCall);
        expectBusy(bloc, freeCall);
        bloc.close();
      });
    });

    test("another partner's response is never played", () async {
      final freeCall = await makeFreeCall();
      repo.wrongId = 'b';
      fakeAsync((async) {
        final bloc = busyCase(async, freeCall);
        expectBusy(bloc, freeCall);
        bloc.close();
      });
    });

    test("each tap fetches the tapped partner's videos, which the call "
        'plays', () async {
      final freeCall = await makeFreeCall({'free_call_used': true});
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(
          repository: repo,
          freeCall: freeCall,
        );
        for (final p in [_a, _b, _a]) {
          bloc.add(DiscoverVideoCallRequested(p));
          async.flushMicrotasks();
          expect(bloc.state.pendingProfile, p);
          bloc.add(const DiscoverVideoCallAdWatched());
          async.flushMicrotasks();
          expect(bloc.state.videoCall, p);
          expect(bloc.state.videos?.id, p.id);
          expect(
            bloc.state.videos?.callVideoUrl(0),
            'https://cdn.test/${p.id}.mp4',
          );
          bloc.add(const DiscoverVideoCallEnded());
          async.flushMicrotasks();
          expect(bloc.state.videos, isNull);
        }
        // One request per tap; none when a call ends.
        expect(repo.videoRequests, ['a', 'b', 'a']);
        bloc.close();
      });
    });
  });

  group('Discover background refresh (keepLoaded)', () {
    test('replaces only the first batch; later batches, paging and the '
        'refresh flag stay', () {
      fakeAsync((async) {
        final bloc = DiscoverBloc(repository: repo)
          ..add(const DiscoverLoaded());
        async.flushMicrotasks();
        bloc.add(const DiscoverLoadMore());
        async.flushMicrotasks();
        expect(bloc.state.profiles.length, 20);
        final second = bloc.state.profiles.sublist(10);

        final states = <DiscoverState>[];
        final sub = bloc.stream.listen(states.add);
        bloc.add(const DiscoverRefreshed(keepLoaded: true));
        async.flushMicrotasks();
        expect(bloc.state.profiles.length, 20);
        expect(bloc.state.profiles.first.id, 'r2-0');
        expect(bloc.state.profiles.sublist(10), second);
        expect(bloc.state.hasMore, isTrue);
        // One quiet update: never a refreshing or loading state.
        expect(states, hasLength(1));
        expect(states.single.isRefreshing, isFalse);
        sub.cancel();
        bloc.close();
      });
    });

    test('a failure keeps the list and shows no error', () {
      fakeAsync((async) {
        final bloc = DiscoverBloc(repository: repo)
          ..add(const DiscoverLoaded());
        async.flushMicrotasks();
        final before = bloc.state;
        repo.profilesFail = true;
        bloc.add(const DiscoverRefreshed(keepLoaded: true));
        async.flushMicrotasks();
        expect(bloc.state, before);
        bloc.close();
      });
    });
  });

  group('one call at a time', () {
    test('an incoming call is on: a video icon tap starts nothing', () async {
      final freeCall = await makeFreeCall();
      var incoming = true;
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(
          repository: repo,
          freeCall: freeCall,
          isOtherCallActive: () => incoming,
        )..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        expect(repo.videoRequests, isEmpty);
        expect(bloc.state.isCallActive, isFalse);
        expect(bloc.state.busyNotice, 0);
        expect(freeCall.isFreeCallUsed, isFalse);

        // The incoming call ended: the next tap works normally.
        incoming = false;
        bloc.add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        expect(bloc.state.videoCall, _a);
        bloc.close();
      });
    });

    test('checking, waiting in the dialog and in a call all count as an '
        'active call', () async {
      final freeCall = await makeFreeCall({'free_call_used': true});
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        expect(bloc.state.isCallActive, isFalse);
        async.flushMicrotasks();
        // Waiting in the "Diamonds Ran Out" dialog.
        expect(bloc.state.isCallActive, isTrue);
        bloc.add(const DiscoverVideoCallAdWatched());
        async.flushMicrotasks();
        expect(bloc.state.isCallActive, isTrue);
        bloc.add(const DiscoverVideoCallEnded());
        async.flushMicrotasks();
        expect(bloc.state.isCallActive, isFalse);
        bloc.close();
      });
    });
  });

  group('one free first call for the whole app', () {
    test('used by an incoming call: the Call icon asks (dialog)', () async {
      final freeCall = await makeFreeCall({'free_call_used': true});
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.accessNotice, isNot(0));
        bloc.close();
      });
    });

    test('an install that used the old Call-icon free video has had its '
        'free call', () async {
      final freeCall = await makeFreeCall({'free_discover_video_used': true});
      expect(freeCall.isFreeCallUsed, isTrue);
    });

    test('free call ends: not free any more; the next call is a normal '
        'one', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        expect(bloc.state.isFreeCall, isTrue);
        bloc.add(const DiscoverVideoCallEnded());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.isFreeCall, isFalse);
        bloc.add(const DiscoverVideoCallRequested(_b));
        async.flushMicrotasks();
        expect(bloc.state.accessNotice, isNot(0), reason: 'Reward dialog');
        bloc.add(const DiscoverVideoCallAdWatched());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, _b);
        expect(bloc.state.isFreeCall, isFalse);
        bloc.close();
      });
    });
  });

  group('check-eligibility on the Continue Call dialog (before its last '
      'video)', () {
    /// A call for [_a] already on screen, not at its last index (so ending
    /// it reaches the Continue Call dialog, not "The Host is Busy").
    DiscoverVideoCallBloc readyCall(
      FakeAsync async,
      FreeCallRepository freeCall,
    ) {
      repo.videoIndex = 0; // index 0 of 0..2: not the last one
      final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
        ..add(const DiscoverVideoCallRequested(_a));
      async.flushMicrotasks();
      expect(bloc.state.videoCall, _a, reason: 'the free call connects');
      return bloc;
    }

    test(
      'a call ending automatically (its duration elapsing) asks '
      'check-eligibility for the partner and shows the Continue Call '
      'dialog with its answer; the call screen closes',
      () async {
        final freeCall = await makeFreeCall();
        fakeAsync((async) {
          final bloc = readyCall(async, freeCall);
          repo.hasEnoughDiamonds = true;
          async.elapse(const Duration(seconds: 30)); // ends by itself
          async.flushMicrotasks();
          expect(bloc.state.videoCall, isNull, reason: 'call screen closed');
          expect(repo.eligibilityRequests, ['a']);
          expect(bloc.state.continuePrompt, _a);
          expect(bloc.state.continueNotice, isNot(0));
          expect(bloc.state.hasEnoughDiamonds, isTrue);
          expect(
            bloc.state.isCallActive,
            isTrue,
            reason: 'held while the dialog is open: nothing else may start',
          );
          bloc.close();
        });
      },
    );

    test(
      'the user manually disconnecting (End) before the duration elapses '
      'asks check-eligibility the same way',
      () async {
        final freeCall = await makeFreeCall();
        fakeAsync((async) {
          final bloc = readyCall(async, freeCall);
          repo.hasEnoughDiamonds = false;
          async.elapse(const Duration(seconds: 5)); // well before 30 s
          bloc.add(const DiscoverVideoCallEnded());
          async.flushMicrotasks();
          expect(bloc.state.videoCall, isNull, reason: 'call screen closed');
          expect(repo.eligibilityRequests, ['a']);
          expect(bloc.state.continuePrompt, _a);
          expect(bloc.state.hasEnoughDiamonds, isFalse);
          // The 30 s timer was cancelled: no late, duplicate end.
          async.elapse(const Duration(seconds: 30));
          expect(repo.eligibilityRequests, ['a']);
          bloc.close();
        });
      },
    );

    test(
      'hasEnoughDiamonds true: "Spend Diamonds & Continue" (same action as '
      'Watch Reward Ad) fetches the videos again and reconnects',
      () async {
        final freeCall = await makeFreeCall();
        fakeAsync((async) {
          final bloc = readyCall(async, freeCall);
          repo.hasEnoughDiamonds = true;
          async.elapse(const Duration(seconds: 30));
          async.flushMicrotasks();
          expect(bloc.state.continuePrompt, _a);
          bloc.add(const DiscoverVideoCallContinueRequested());
          async.flushMicrotasks();
          expect(repo.videoRequests, ['a', 'a'], reason: 'fetched again');
          expect(bloc.state.videoCall, _a);
          expect(bloc.state.continuePrompt, isNull);
          bloc.close();
        });
      },
    );

    test(
      'hasEnoughDiamonds false: closing the dialog without the ad ends '
      'nothing more, same as the original "Diamonds Ran Out" dialog',
      () async {
        final freeCall = await makeFreeCall();
        fakeAsync((async) {
          final bloc = readyCall(async, freeCall);
          repo.hasEnoughDiamonds = false;
          async.elapse(const Duration(seconds: 30));
          async.flushMicrotasks();
          expect(bloc.state.continuePrompt, _a);
          bloc.add(const DiscoverVideoCallContinueDismissed());
          async.flushMicrotasks();
          expect(bloc.state.continuePrompt, isNull);
          expect(bloc.state.videoCall, isNull);
          expect(bloc.state.isCallActive, isFalse);
          bloc.close();
        });
      },
    );

    test(
      'a failing check-eligibility request is treated as not enough '
      'diamonds (fail-safe), not a crash',
      () async {
        final freeCall = await makeFreeCall();
        fakeAsync((async) {
          final bloc = readyCall(async, freeCall);
          repo.eligibilityFails = true;
          async.elapse(const Duration(seconds: 30));
          async.flushMicrotasks();
          expect(bloc.state.continuePrompt, _a);
          expect(bloc.state.hasEnoughDiamonds, isFalse);
          bloc.close();
        });
      },
    );
  });
}
