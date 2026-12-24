import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/data/models/discover_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_bloc.dart';

/// Hands out scripted batches; each call can be held until released.
class _Repo extends Fake implements DiscoverRepository {
  final List<List<String>> batches = [];
  final List<bool> hasMore = [];
  final List<Map<String, Object?>> calls = [];
  Completer<void>? gate;

  @override
  Future<DiscoverResponse> getProfiles({
    int? page,
    int limit = 10,
    bool? isVip,
  }) async {
    calls.add({'page': page, 'limit': limit, 'isVip': isVip});
    final i = calls.length - 1;
    if (gate != null) await gate!.future;
    return DiscoverResponse(
      limit: limit,
      hasMore: hasMore[i],
      profiles: [for (final id in batches[i]) ProfileModel(id: id, name: id)],
    );
  }
}

List<String> _ids(String p, int from, int to) => [
  for (var i = from; i < to; i++) '$p$i',
];

Future<void> _settle(DiscoverBloc bloc) => Future<void>.delayed(Duration.zero);

void main() {
  test('appends batches in order until hasMore is false', () async {
    final repo = _Repo()
      ..batches.addAll([_ids('a', 0, 10), _ids('a', 10, 20), _ids('a', 20, 25)])
      ..hasMore.addAll([true, true, false]);
    final bloc = DiscoverBloc(repository: repo)..add(const DiscoverLoaded());
    await _settle(bloc);
    bloc.add(const DiscoverLoadMore());
    await _settle(bloc);
    bloc.add(const DiscoverLoadMore());
    await _settle(bloc);
    expect(bloc.state.profiles.map((p) => p.id), _ids('a', 0, 25));
    expect(bloc.state.hasMore, isFalse);

    bloc.add(const DiscoverLoadMore()); // ignored: hasMore = false
    await _settle(bloc);
    expect(repo.calls.length, 3);
    // Only limit + isVip, never a made-up page number.
    expect(
      repo.calls.every((c) => c['page'] == null && c['limit'] == 10),
      isTrue,
    );
    await bloc.close();
  });

  test('the server picks at random: who is still in sight is left out', () async {
    final repo = _Repo()
      ..batches.addAll([
        ['a0', 'a1', 'a1'],
        ['a0', 'a2'],
      ])
      ..hasMore.addAll([true, false]);
    final bloc = DiscoverBloc(repository: repo)..add(const DiscoverLoaded());
    await _settle(bloc);
    expect(bloc.state.profiles.map((p) => p.id), ['a0', 'a1', 'a1']);
    bloc.add(const DiscoverLoadMore());
    await _settle(bloc);
    // Appended after the old list, nothing removed or reordered.
    expect(bloc.state.profiles.map((p) => p.id), ['a0', 'a1', 'a1', 'a2']);
    expect(bloc.state.hasMore, isFalse);
    await bloc.close();
  });

  test('never ends: everybody comes again when the server has no more, or '
      'cannot be reached', () async {
    final repo = _Repo()
      ..batches.add(_ids('a', 0, 10))
      ..hasMore.add(true);
    final bloc = DiscoverBloc(repository: repo)..add(const DiscoverLoaded());
    await _settle(bloc);

    // The request fails (no second batch): the list goes on all the same.
    bloc.add(const DiscoverLoadMore());
    await _settle(bloc);
    expect(bloc.state.profiles.length, 20);
    expect(bloc.state.loadMoreFailed, isFalse);

    // And so on, without the same person twice within a screen.
    for (var n = 3; n <= 6; n++) {
      bloc.add(const DiscoverLoadMore());
      await _settle(bloc);
      expect(bloc.state.profiles.length, n * 10);
    }
    final ids = [for (final p in bloc.state.profiles) p.id];
    for (var i = 0; i + 6 <= ids.length; i++) {
      expect(ids.sublist(i, i + 6).toSet(), hasLength(6));
    }
    await bloc.close();
  });

  test('one request at a time', () async {
    final repo = _Repo()
      ..batches.addAll([_ids('a', 0, 10), _ids('a', 10, 20)])
      ..hasMore.addAll([true, true]);
    final bloc = DiscoverBloc(repository: repo)..add(const DiscoverLoaded());
    await _settle(bloc);
    repo.gate = Completer();
    bloc
      ..add(const DiscoverLoadMore())
      ..add(const DiscoverLoadMore())
      ..add(const DiscoverLoadMore());
    await _settle(bloc);
    expect(repo.calls.length, 2);
    repo.gate!.complete();
    await _settle(bloc);
    expect(bloc.state.profiles.length, 20);
    await bloc.close();
  });

  test(
    'refresh during a bottom load: the stale batch is not appended',
    () async {
      final repo = _Repo()
        ..batches.addAll([
          _ids('a', 0, 10),
          _ids('old', 0, 10),
          _ids('b', 0, 10),
        ])
        ..hasMore.addAll([true, true, true]);
      final bloc = DiscoverBloc(repository: repo)..add(const DiscoverLoaded());
      await _settle(bloc);
      repo.gate = Completer();
      bloc.add(const DiscoverLoadMore());
      await _settle(bloc);
      bloc.add(const DiscoverRefreshed());
      await _settle(bloc);
      repo.gate!.complete();
      await _settle(bloc);
      await _settle(bloc);
      // Fresh list only; the first-8 video rule starts again from index 0.
      expect(bloc.state.profiles.map((p) => p.id), _ids('b', 0, 10));
      expect(bloc.state.isLoadingMore, isFalse);
      await bloc.close();
    },
  );

  test(
    'DiscoverPartnerBlocked drops the partner at once, wherever they are, '
    'even beyond the first batch',
    () async {
      final repo = _Repo()
        ..batches.addAll([_ids('a', 0, 10), _ids('a', 10, 20)])
        ..hasMore.addAll([true, false]);
      final bloc = DiscoverBloc(repository: repo)..add(const DiscoverLoaded());
      await _settle(bloc);
      bloc.add(const DiscoverLoadMore());
      await _settle(bloc);
      expect(bloc.state.profiles.map((p) => p.id), _ids('a', 0, 20));

      // 'a15' sits in the second (already-loaded) batch, past page 1.
      bloc.add(const DiscoverPartnerBlocked('a15'));
      await _settle(bloc);
      expect(
        bloc.state.profiles.map((p) => p.id),
        _ids('a', 0, 15) + _ids('a', 16, 20),
      );

      // Not (or no longer) in the list: no-op, no error.
      bloc.add(const DiscoverPartnerBlocked('a15'));
      await _settle(bloc);
      expect(
        bloc.state.profiles.map((p) => p.id),
        _ids('a', 0, 15) + _ids('a', 16, 20),
      );
      await bloc.close();
    },
  );
}
