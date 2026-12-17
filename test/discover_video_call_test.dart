import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/call_eligibility_response.dart';
import 'package:mitra_user_app/data/models/call_token.dart';
import 'package:mitra_user_app/data/models/discover_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/data/repositories/free_call_repository.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_bloc.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_video_call_bloc.dart';

/// The Discover list and check-eligibility; everything else is unused.
/// The video and fallback API scenarios live in `call_flow_test.dart`.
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

  CallToken nextToken = const CallToken(
    callId: 'c1',
    channel: 'chan1',
    token: 'tok1',
    uid: 11,
    publisherUid: 99,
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

  group('Step 1: check-eligibility before call:start', () {
    test('eligible real partner starts realCall', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        expect(repo.eligibilityRequests, ['a']);
        expect(bloc.state.realCall, _a);
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.connectionErrorNotice, 0);
        bloc.close();
      });
    });

    test('eligible not-real partner also starts realCall (call:start)', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_notReal));
        async.flushMicrotasks();
        expect(repo.eligibilityRequests, ['c']);
        expect(bloc.state.realCall, _notReal);
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.connectionErrorNotice, 0);
        bloc.close();
      });
    });

    test('insufficient diamonds opens accessNotice and does not start call', () async {
      final freeCall = await makeFreeCall();
      repo.hasEnoughDiamonds = false;
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        expect(repo.eligibilityRequests, ['a']);
        expect(bloc.state.realCall, isNull);
        expect(bloc.state.accessNotice, 1);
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
        expect(repo.eligibilityRequests, ['a', 'a']);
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
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        repo.hasEnoughDiamonds = false;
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
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        repo.eligibilityFails = true;
        bloc.add(const DiscoverRealCallFinished());
        async.flushMicrotasks();
        expect(bloc.state.continuePrompt, _a);
        expect(bloc.state.hasEnoughDiamonds, isFalse);
        bloc.close();
      });
    });
  });

  group('Archive & 404 No unwatched videos remaining', () {
    test('allVideosWatched == true archives partner when video call ends', () async {
      final freeCall = await makeFreeCall();
      repo.nextToken = const CallToken(
        callId: 'c1',
        channel: 'chan1',
        token: 'tok1',
        uid: 11,
        publisherUid: 99,
        allVideosWatched: true,
        intervalSeconds: 15,
      );
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        expect(bloc.state.isAutomaticRecordedCall, isFalse);
        bloc.add(const DiscoverVideoCallFallbackRequested(_a));
        async.flushMicrotasks();
        expect(bloc.state.videoCall, _a);
        expect(bloc.state.isAutomaticRecordedCall, isFalse);
        expect(bloc.state.videoCallToken?.allVideosWatched, isTrue);
        expect(bloc.state.archiveNotice, 0);

        bloc.add(const DiscoverVideoCallEnded());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.archiveProfile, _a);
        expect(bloc.state.archiveNotice, 1);
        bloc.close();
      });
    });

    test('DiscoverRecordedCallAccepted sets isAutomaticRecordedCall true and clears on end', () async {
      final freeCall = await makeFreeCall();
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverRecordedCallAccepted(_notReal));
        async.flushMicrotasks();
        expect(bloc.state.videoCall, _notReal);
        expect(bloc.state.isAutomaticRecordedCall, isTrue);

        bloc.add(const DiscoverVideoCallEnded());
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.isAutomaticRecordedCall, isFalse);
        bloc.close();
      });
    });

    test('404 No unwatched videos remaining shows busy dialog and archives partner', () async {
      final freeCall = await makeFreeCall();
      repo.tokenError = const ApiException(
        'No unwatched videos remaining',
        statusCode: 404,
      );
      fakeAsync((async) {
        final bloc = DiscoverVideoCallBloc(repository: repo, freeCall: freeCall)
          ..add(const DiscoverVideoCallRequested(_a));
        async.flushMicrotasks();
        bloc.add(const DiscoverVideoCallFallbackRequested(_a));
        async.flushMicrotasks();
        expect(bloc.state.videoCall, isNull);
        expect(bloc.state.realCall, isNull);
        expect(bloc.state.busyPrompt, _a);
        expect(bloc.state.busyNotice, 1);
        expect(bloc.state.archiveProfile, _a);
        expect(bloc.state.archiveNotice, 1);
        expect(bloc.state.cancelRealCallNotice, 1);
        bloc.close();
      });
    });

    test('DiscoverPartnerArchived removes partner from Discover profiles', () {
      fakeAsync((async) {
        final discover = DiscoverBloc(repository: repo)
          ..add(const DiscoverLoaded());
        async.flushMicrotasks();
        final first = discover.state.profiles.first;
        discover.add(DiscoverPartnerArchived(first));
        async.flushMicrotasks();
        expect(discover.state.profiles.any((p) => p.id == first.id), isFalse);
        expect(discover.state.archivedProfiles, [first]);
        discover.close();
      });
    });
  });
}
