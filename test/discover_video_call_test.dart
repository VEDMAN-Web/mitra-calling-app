import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/call_eligibility_response.dart';
import 'package:mitra_user_app/data/models/discover_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/free_call_repository.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_bloc.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_video_call_bloc.dart';

/// The Discover list and check-eligibility; everything else is unused.
/// There is no more `/videos` request: [DiscoverVideoCallBloc] decides
/// real-vs-busy from each [ProfileModel.isReal] it is handed directly, so
/// the real-call and no-answer-fallback scenarios live in
/// `real_call_test.dart` instead, alongside `DiscoverVideoCallBloc`'s
/// `checkCallEligibility` usage after a real call.
class _FakeRepo extends Fake implements DiscoverRepository {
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

const _a = ProfileModel(id: 'a', name: 'Aanya', isReal: true);
const _b = ProfileModel(id: 'b', name: 'Bela', isReal: true);
const _notReal = ProfileModel(id: 'c', name: 'Cara');

void main() {
  late _FakeRepo repo;

  Future<FreeCallRepository> makeFreeCall([Map<String, Object>? values]) async {
    SharedPreferences.setMockInitialValues(values ?? {});
    return FreeCallRepository(prefs: await SharedPreferences.getInstance());
  }

  setUp(() => repo = _FakeRepo());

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

  group('every tap decides real-vs-busy from isReal at once', () {
    test('a real partner connects directly, no request', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        expect(bloc.state.realCall, _a);
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.busyNotice, 0);
        bloc.close();
      });
    });

    test('a not-real partner shows "The Host is Busy" at once, then a '
        'fresh Discover list', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_notReal));
        async.flushMicrotasks();
        expect(bloc.state.realCall, isNull);
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.busyNotice, isNot(0));
        expect(bloc.state.discoverRefreshNotice, isNot(0));
        expect(bloc.state.isCallActive, isFalse);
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
        expect(bloc.state.isCallActive, isFalse);
        expect(bloc.state.realCall, isNull);

        // The incoming call ended: the next tap works normally.
        incoming = false;
        bloc.add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        expect(bloc.state.realCall, _a);
        bloc.close();
      });
    });

    test('a real call on screen, or waiting in the Continue Call dialog, '
        'both block the next tap', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        expect(bloc.state.isCallActive, isTrue);
        // A second tap meanwhile starts nothing.
        bloc.add(const DiscoverVideoCallRequested(_b));
        async.flushMicrotasks();
        expect(bloc.state.realCall, _a);

        bloc.add(const DiscoverRealCallFinished());
        async.flushMicrotasks();
        expect(
          bloc.state.isCallActive,
          isTrue,
          reason: 'held while the Continue Call dialog is open',
        );
        bloc.add(const DiscoverVideoCallRequested(_b));
        async.flushMicrotasks();
        expect(bloc.state.realCall, isNull, reason: 'still blocked');

        bloc.add(const DiscoverVideoCallContinueDismissed());
        async.flushMicrotasks();
        expect(bloc.state.isCallActive, isFalse);
        bloc.close();
      });
    });
  });

  group('check-eligibility on the Continue Call dialog (after a real '
      'call ends)', () {
    test('asks check-eligibility for the partner and opens the dialog '
        'with its answer', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        repo.hasEnoughDiamonds = true;
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        bloc.add(const DiscoverRealCallFinished());
        async.flushMicrotasks();
        expect(repo.eligibilityRequests, ['a']);
        expect(bloc.state.continuePrompt, _a);
        expect(bloc.state.continueNotice, isNot(0));
        expect(bloc.state.hasEnoughDiamonds, isTrue);
        bloc.close();
      });
    });

    test('Watch Ad to Continue reconnects the same partner directly, no '
        'request', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        bloc.add(const DiscoverRealCallFinished());
        async.flushMicrotasks();
        expect(bloc.state.continuePrompt, _a);
        bloc.add(const DiscoverVideoCallContinueRequested());
        async.flushMicrotasks();
        expect(bloc.state.realCall, _a);
        expect(bloc.state.continuePrompt, isNull);
        bloc.close();
      });
    });

    test('closing the dialog without the ad ends nothing more', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        repo.hasEnoughDiamonds = false;
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        bloc.add(const DiscoverRealCallFinished());
        async.flushMicrotasks();
        expect(bloc.state.continuePrompt, _a);
        bloc.add(const DiscoverVideoCallContinueDismissed());
        async.flushMicrotasks();
        expect(bloc.state.continuePrompt, isNull);
        expect(bloc.state.realCall, isNull);
        expect(bloc.state.isCallActive, isFalse);
        bloc.close();
      });
    });

    test('a failing request is treated as not enough diamonds (fail-safe), '
        'not a crash', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        repo.eligibilityFails = true;
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        bloc.add(const DiscoverRealCallFinished());
        async.flushMicrotasks();
        expect(bloc.state.continuePrompt, _a);
        expect(bloc.state.hasEnoughDiamonds, isFalse);
        bloc.close();
      });
    });
  });
}
