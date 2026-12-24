import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/favorite_toast.dart';
import 'package:mitra_user_app/data/models/reel_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/features/reels/bloc/reels_bloc.dart';

class _Repo extends Fake implements DiscoverRepository {
  final List<List<ReelModel>> batches = [];
  int calls = 0;
  int? lastLimit;
  bool? favoriteAnswer = true;
  final List<String> toggled = [];

  @override
  Future<ReelsResponse> getReels({int limit = 10}) async {
    lastLimit = limit;
    final i = calls++;
    if (i >= batches.length) throw ApiException('boom');
    return ReelsResponse(reels: batches[i], limit: limit);
  }

  @override
  Future<bool> toggleFavorite(String profileId) async {
    toggled.add(profileId);
    final a = favoriteAnswer;
    if (a == null) throw ApiException('nope');
    return a;
  }
}

List<ReelModel> _reels(String p, int n) => [
  for (var i = 0; i < n; i++)
    ReelModel(partnerId: '$p$i', name: '$p$i', reelUrl: '/r/$p$i.mp4'),
];

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('parses the reels array and drops entries without id / url', () {
    final r = ReelsResponse.fromJson({
      'reels': [
        {
          'partnerId': 'p1',
          'name': 'Aanya',
          'age': 24,
          'avatarUrl': '/a.jpg',
          'reelUrl': '/uploads/r.mp4',
          'reelIndex': 2,
          'isFavorited': true,
        },
        {'partnerId': 'p2', 'name': 'no url'},
      ],
    }, limit: 10);
    expect(r.reels, hasLength(1));
    expect(r.reels.single.reelIndex, 2);
    expect(r.reels.single.isFavorited, isTrue);
    expect(r.reels.single.videoUrl, endsWith('/uploads/r.mp4'));
    expect(r.reels.single.key, 'p1#2');
  });

  test('the blank test files on the server are left out', () {
    final r = ReelsResponse.fromJson({
      'reels': [
        for (final file in ['dummy-reel-6b05-1.mp4', '1796992228480-88.mp4'])
          {'partnerId': 'p', 'name': 'P', 'reelUrl': 'https://r2.test/$file'},
      ],
    }, limit: 2);
    expect(r.reels.single.reelUrl, 'https://r2.test/1796992228480-88.mp4');
    expect(r.hasMore, isTrue, reason: 'the batch itself was full');
  });

  test('loads with limit=50, pages, and de-duplicates', () async {
    final repo = _Repo()
      ..batches.addAll([
        _reels('a', 50),
        [..._reels('a', 3), ..._reels('b', 4)],
      ]);
    final bloc = ReelsBloc(repository: repo)..add(const ReelsLoaded());
    await _settle();
    expect(repo.lastLimit, 50);
    expect(bloc.state.reels, hasLength(50));
    expect(bloc.state.hasMore, isTrue);
    bloc.add(const ReelsLoadMore());
    await _settle();
    expect(bloc.state.reels, hasLength(54)); // 3 duplicates dropped
    bloc.add(const ReelsLoaded()); // already loaded: ignored
    await _settle();
    expect(repo.calls, 2);
  });

  test('failure then retry', () async {
    final repo = _Repo();
    final bloc = ReelsBloc(repository: repo)..add(const ReelsLoaded());
    await _settle();
    expect(bloc.state.status, ReelsStatus.failure);
    repo.batches.add(_reels('a', 2));
    repo.calls = 0;
    bloc.add(const ReelsLoaded());
    await _settle();
    expect(bloc.state.status, ReelsStatus.success);
    expect(bloc.state.isEmpty, isFalse);
  });

  test('favorite uses the partnerId, updates on the response only', () async {
    final repo = _Repo()..batches.add(_reels('a', 2));
    final bloc = ReelsBloc(repository: repo)..add(const ReelsLoaded());
    await _settle();
    bloc.add(const ReelFavoriteToggled('a1'));
    await Future<void>.delayed(Duration.zero);
    expect(repo.toggled, ['a1']);
    await _settle();
    expect(bloc.state.reels[1].isFavorited, isTrue);
    expect(bloc.state.reels[0].isFavorited, isFalse);
    expect(bloc.state.toast?.type, FavoriteToastType.added);

    repo.favoriteAnswer = null; // API failure: icon stays, error toast
    bloc.add(const ReelFavoriteToggled('a1'));
    await _settle();
    await _settle();
    expect(bloc.state.reels[1].isFavorited, isTrue);
    expect(bloc.state.toast?.type, FavoriteToastType.failed);
    expect(bloc.state.favoritePending, isEmpty);
  });
}
