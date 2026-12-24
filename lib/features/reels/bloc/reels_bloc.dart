import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/favorite_toast.dart';
import '../../../data/models/reel_model.dart';
import '../../../data/repositories/discover_repository.dart';

part 'reels_event.dart';
part 'reels_state.dart';

/// The Reels tab: `GET /api/discover/reels?limit=50`, with paging and the
/// existing favorite API (`POST /api/discover/{partnerId}/favorite`).
class ReelsBloc extends Bloc<ReelsEvent, ReelsState> {
  ReelsBloc({required DiscoverRepository repository})
    : _repository = repository,
      super(const ReelsState()) {
    on<ReelsLoaded>(_onLoaded);
    on<ReelsRefreshed>(_onRefreshed);
    on<ReelsLoadMore>(_onLoadMore);
    on<ReelFavoriteToggled>(_onFavoriteToggled);
    on<ReelFavoriteSynced>(_onFavoriteSynced);
  }

  /// The most the server gives at once: partners without a usable reel are
  /// left out, so a small batch could come out empty.
  static const int pageSize = 50;

  final DiscoverRepository _repository;

  /// Bumped by every refresh so a slower "load more" cannot append to the
  /// new list.
  int _generation = 0;

  Future<void> _onLoaded(ReelsLoaded event, Emitter<ReelsState> emit) async {
    if (state.status == ReelsStatus.loading ||
        state.status == ReelsStatus.success) {
      return;
    }
    await _loadFirst(emit);
  }

  Future<void> _onRefreshed(
    ReelsRefreshed event,
    Emitter<ReelsState> emit,
  ) async {
    if (state.status == ReelsStatus.loading) return;
    await _loadFirst(emit);
  }

  Future<void> _loadFirst(Emitter<ReelsState> emit) async {
    _generation++;
    emit(
      ReelsState(
        status: ReelsStatus.loading,
        favoritePending: state.favoritePending,
      ),
    );
    try {
      final response = await _repository.getReels(limit: pageSize);
      emit(
        ReelsState(
          status: ReelsStatus.success,
          reels: response.reels,
          hasMore: response.hasMore,
          favoritePending: state.favoritePending,
        ),
      );
    } catch (e) {
      emit(
        ReelsState(
          status: ReelsStatus.failure,
          errorMessage: _message(e),
          favoritePending: state.favoritePending,
        ),
      );
    }
  }

  Future<void> _onLoadMore(
    ReelsLoadMore event,
    Emitter<ReelsState> emit,
  ) async {
    if (state.status != ReelsStatus.success ||
        !state.hasMore ||
        state.isLoadingMore) {
      return;
    }
    emit(state.copyWith(isLoadingMore: true));
    final generation = _generation;
    try {
      // Same request again: the server picks the next batch.
      final response = await _repository.getReels(limit: pageSize);
      if (generation != _generation) return;
      final known = {for (final r in state.reels) r.key};
      final fresh = [
        for (final r in response.reels)
          if (known.add(r.key)) r,
      ];
      emit(
        state.copyWith(
          reels: [...state.reels, ...fresh],
          // Nothing new: the server has no more to give.
          hasMore: fresh.isNotEmpty && response.hasMore,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      if (generation != _generation) return;
      // Quiet: the reels already loaded keep playing; the next swipe near
      // the end tries again.
      emit(state.copyWith(isLoadingMore: false));
    }
  }

  /// Not optimistic: the icon changes once the server answers, with the
  /// value it returns (so it always matches the backend).
  Future<void> _onFavoriteToggled(
    ReelFavoriteToggled event,
    Emitter<ReelsState> emit,
  ) async {
    final id = event.partnerId;
    if (state.favoritePending.contains(id)) return;
    final index = state.reels.indexWhere((r) => r.partnerId == id);
    if (index < 0) return;
    final name = state.reels[index].name;
    emit(state.copyWith(favoritePending: {...state.favoritePending, id}));
    try {
      final isFavorited = await _repository.toggleFavorite(id);
      emit(
        state.copyWith(
          reels: _withFavorite(id, isFavorited),
          favoritePending: {...state.favoritePending}..remove(id),
          toast: _toast(
            isFavorited ? FavoriteToastType.added : FavoriteToastType.removed,
            name,
          ),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          favoritePending: {...state.favoritePending}..remove(id),
          toast: _toast(FavoriteToastType.failed, name, _message(e)),
        ),
      );
    }
  }

  void _onFavoriteSynced(ReelFavoriteSynced event, Emitter<ReelsState> emit) {
    if (state.favoritePending.contains(event.partnerId)) return;
    final current = state.reels.where((r) => r.partnerId == event.partnerId);
    if (current.isEmpty ||
        current.every((r) => r.isFavorited == event.isFavorited)) {
      return;
    }
    emit(
      state.copyWith(reels: _withFavorite(event.partnerId, event.isFavorited)),
    );
  }

  /// A partner can have several reels: all of them follow the favorite.
  List<ReelModel> _withFavorite(String partnerId, bool isFavorited) => [
    for (final r in state.reels)
      r.partnerId == partnerId ? r.copyWith(isFavorited: isFavorited) : r,
  ];

  int _toastCounter = 0;

  FavoriteToast _toast(
    FavoriteToastType type,
    String name, [
    String? message,
  ]) => FavoriteToast(
    id: ++_toastCounter,
    type: type,
    profileName: name,
    message: message,
  );

  static String _message(Object error) =>
      error is ApiException ? error.message : AppStrings.somethingWentWrong;
}
