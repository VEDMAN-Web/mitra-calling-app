import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../data/models/discover_response.dart';
import '../../../data/models/favorite_toast.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/discover_repository.dart';

part 'discover_event.dart';
part 'discover_state.dart';

/// The Exclusive Discover list.
class DiscoverBloc extends Bloc<DiscoverEvent, DiscoverState> {
  DiscoverBloc({
    required DiscoverRepository repository,
    Stream<PartnerStatusChange>? statusChanges,
    Stream<void>? reconnected,
  }) : _repository = repository,
       super(const DiscoverState()) {
    on<DiscoverLoaded>(_onLoaded);
    on<DiscoverRefreshed>(_onRefreshed);
    on<DiscoverLoadMore>(_onLoadMore);
    on<FavoriteToggled>(_onFavoriteToggled);
    on<FavoriteSynced>(_onFavoriteSynced);
    on<DiscoverPartnerStatusChanged>(_onPartnerStatusChanged);
    on<DiscoverPartnerBlocked>(_onPartnerBlocked);
    on<DiscoverPartnerArchived>(_onPartnerArchived);
    // Live availability (`partner:status_changed`) on top of the API's
    // `isOnline`; a fresh list from the API replaces it. Nothing is replayed
    // after a reconnect, so the first batch is read again then.
    _subscriptions = [
      ?statusChanges?.listen(
        (c) => add(DiscoverPartnerStatusChanged(c.partnerId, c.isOnline)),
      ),
      ?reconnected?.listen((_) {
        if (state.status == DiscoverStatus.success) {
          add(const DiscoverRefreshed(keepLoaded: true));
        }
      }),
    ];
  }

  late final List<StreamSubscription<Object?>> _subscriptions;

  void _onPartnerStatusChanged(
    DiscoverPartnerStatusChanged event,
    Emitter<DiscoverState> emit,
  ) {
    // Not in this list, or already showing it: nothing to rebuild.
    if (state.profiles.every(
      (p) => p.id != event.partnerId || p.isOnline == event.isOnline,
    )) {
      return;
    }
    emit(
      state.copyWith(
        profiles: [
          for (final p in state.profiles)
            p.id == event.partnerId ? p.copyWith(isOnline: event.isOnline) : p,
        ],
      ),
    );
  }

  /// Drops the blocked partner from whatever is on screen right now, no
  /// matter which batch they are in; not in the list (not loaded, or
  /// already removed): nothing to do.
  void _onPartnerBlocked(
    DiscoverPartnerBlocked event,
    Emitter<DiscoverState> emit,
  ) {
    if (state.profiles.every((p) => p.id != event.partnerId)) return;
    emit(
      state.copyWith(
        profiles: [
          for (final p in state.profiles)
            if (p.id != event.partnerId) p,
        ],
      ),
    );
  }

  /// Moves [event.profile] to [DiscoverState.archivedProfiles] and drops it
  /// from [DiscoverState.profiles] immediately.
  void _onPartnerArchived(
    DiscoverPartnerArchived event,
    Emitter<DiscoverState> emit,
  ) {
    final partner = event.profile;
    final alreadyArchived =
        state.archivedProfiles.any((p) => p.id == partner.id);
    final updatedArchive = alreadyArchived
        ? state.archivedProfiles
        : [...state.archivedProfiles, partner];
    final updatedProfiles = [
      for (final p in state.profiles)
        if (p.id != partner.id) p,
    ];
    if (alreadyArchived && updatedProfiles.length == state.profiles.length) {
      return;
    }
    emit(
      state.copyWith(
        profiles: updatedProfiles,
        archivedProfiles: updatedArchive,
      ),
    );
  }

  List<ProfileModel> _excludeArchived(List<ProfileModel> items) {
    if (state.archivedProfiles.isEmpty) return items;
    final archivedIds = {for (final p in state.archivedProfiles) p.id};
    return [
      for (final p in items)
        if (!archivedIds.contains(p.id)) p,
    ];
  }

  @override
  Future<void> close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    return super.close();
  }

  static const int pageSize = 10;

  final DiscoverRepository _repository;

  /// Bumped by every refresh so a slower bottom load cannot append to the
  /// new list.
  int _generation = 0;

  /// A quiet [DiscoverRefreshed.keepLoaded] update is running.
  bool _quietRefreshing = false;

  Future<void> _onLoaded(
    DiscoverLoaded event,
    Emitter<DiscoverState> emit,
  ) async {
    if (state.status == DiscoverStatus.loading) return;
    emit(const DiscoverState(status: DiscoverStatus.loading));
    try {
      final response = await _fetch();
      emit(
        DiscoverState(
          status: DiscoverStatus.success,
          profiles: _excludeArchived(response.profiles),
          archivedProfiles: state.archivedProfiles,
          hasMore: response.hasMore,
        ),
      );
    } catch (e) {
      emit(
        DiscoverState(
          status: DiscoverStatus.failure,
          archivedProfiles: state.archivedProfiles,
          errorMessage: _message(e),
        ),
      );
    }
  }

  Future<void> _onRefreshed(
    DiscoverRefreshed event,
    Emitter<DiscoverState> emit,
  ) async {
    if (event.keepLoaded) return _quietRefresh(emit);
    if (state.isRefreshing || state.status == DiscoverStatus.loading) return;
    // Any bottom load still running belongs to the old list: drop it.
    _generation++;
    emit(
      state.copyWith(
        isRefreshing: true,
        isLoadingMore: false,
        loadMoreFailed: false,
      ),
    );
    try {
      // A fresh list replaces the old one (the next batch starts over).
      final response = await _fetch();
      emit(
        DiscoverState(
          status: DiscoverStatus.success,
          profiles: _excludeArchived(response.profiles),
          archivedProfiles: state.archivedProfiles,
          hasMore: response.hasMore,
          favoritePending: state.favoritePending,
        ),
      );
    } catch (e) {
      // Keep what is on screen and report the error.
      emit(
        state.copyWith(
          isRefreshing: false,
          status: state.profiles.isEmpty ? DiscoverStatus.failure : null,
          errorMessage: _message(e),
        ),
      );
    }
  }

  /// Fresh first batch in place of the current one; everything after it
  /// (loaded batches, paging, card positions) stays as it is.
  Future<void> _quietRefresh(Emitter<DiscoverState> emit) async {
    if (_quietRefreshing ||
        state.status != DiscoverStatus.success ||
        state.isRefreshing) {
      return;
    }
    _quietRefreshing = true;
    final generation = _generation;
    try {
      final response = await _fetch();
      // A pull-to-refresh replaced the list meanwhile: it is newer.
      if (generation != _generation || emit.isDone) return;
      final keep = state.profiles.length > pageSize
          ? state.profiles.sublist(pageSize)
          : const <ProfileModel>[];
      emit(
        state.copyWith(
          profiles: [..._excludeArchived(response.profiles), ...keep],
          // More batches loaded: paging carries on as before.
          hasMore: keep.isEmpty ? response.hasMore : state.hasMore,
        ),
      );
    } catch (_) {
      // Quiet: the current list stays, no error is shown.
    } finally {
      _quietRefreshing = false;
    }
  }

  Future<void> _onLoadMore(
    DiscoverLoadMore event,
    Emitter<DiscoverState> emit,
  ) async {
    if (state.status != DiscoverStatus.success ||
        state.isLoadingMore ||
        state.isRefreshing) {
      return;
    }
    // Everybody was shown: go round again, so the list never ends.
    if (!state.hasMore) {
      final again = _everybodyAgain();
      if (again.isNotEmpty) {
        emit(state.copyWith(profiles: [...state.profiles, ...again]));
      }
      return;
    }
    emit(state.copyWith(isLoadingMore: true, loadMoreFailed: false));
    final generation = _generation;
    try {
      // Same request again: the server picks the next batch.
      final response = await _fetch();
      // A refresh replaced the list meanwhile: this batch is stale.
      if (generation != _generation) return;
      // The server picks at random: skip who is still in sight.
      final inSight = {
        for (final p in state.profiles.reversed.take(_inSight)) p.id,
      };
      final fresh = [
        for (final p in _excludeArchived(response.profiles))
          if (!inSight.contains(p.id)) p,
      ];
      emit(
        state.copyWith(
          // Appended after the existing cards, so card positions (and the
          // first-8 video rule) never change.
          profiles: [
            ...state.profiles,
            ...fresh.isEmpty ? _everybodyAgain() : fresh,
          ],
          // Keep going until the server says there is nothing more.
          hasMore: response.hasMore,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      if (generation != _generation) return;
      // Carry on with the profiles already here; the next batch tries again.
      final again = _everybodyAgain();
      emit(
        state.copyWith(
          profiles: [...state.profiles, ...again],
          isLoadingMore: false,
          loadMoreFailed: again.isEmpty,
        ),
      );
    }
  }

  /// Cards that can be on screen together with the next batch.
  static const int _inSight = 6;

  /// Each profile once, the one shown longest ago first. Empty when there
  /// are so few that the same faces would sit next to each other.
  List<ProfileModel> _everybodyAgain() {
    final seen = <String>{};
    final latestFirst = [
      for (final p in state.profiles.reversed)
        if (seen.add(p.id)) p,
    ];
    return latestFirst.length < _inSight
        ? const []
        : latestFirst.reversed.toList();
  }

  /// Optimistic toggle: the icon flips immediately, then settles on the value
  /// the server returns, or reverts if the request fails. A profile with a
  /// request in flight ignores further taps.
  Future<void> _onFavoriteToggled(
    FavoriteToggled event,
    Emitter<DiscoverState> emit,
  ) async {
    final id = event.profileId;
    if (state.favoritePending.contains(id)) return;
    final index = state.profiles.indexWhere((p) => p.id == id);
    if (index < 0) return;

    final before = state.profiles[index];
    emit(
      state.copyWith(
        profiles: _withFavorite(id, !before.isFavorited),
        favoritePending: {...state.favoritePending, id},
      ),
    );

    try {
      final isFavorited = await _repository.toggleFavorite(id);
      emit(
        state.copyWith(
          profiles: _withFavorite(id, isFavorited),
          favoritePending: {...state.favoritePending}..remove(id),
          toast: _toast(
            isFavorited ? FavoriteToastType.added : FavoriteToastType.removed,
            before.name,
          ),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          profiles: _withFavorite(id, before.isFavorited),
          favoritePending: {...state.favoritePending}..remove(id),
          toast: _toast(FavoriteToastType.failed, before.name, _message(e)),
        ),
      );
    }
  }

  /// The profile screen changed a favorite: mirror it in the grid (the API
  /// call was already made there).
  void _onFavoriteSynced(FavoriteSynced event, Emitter<DiscoverState> emit) {
    if (state.favoritePending.contains(event.profileId)) return;
    emit(
      state.copyWith(
        profiles: _withFavorite(event.profileId, event.isFavorited),
      ),
    );
  }

  List<ProfileModel> _withFavorite(String id, bool isFavorited) => [
    for (final p in state.profiles)
      p.id == id ? p.copyWith(isFavorited: isFavorited) : p,
  ];

  int _toastCounter = 0;

  FavoriteToast _toast(
    FavoriteToastType type,
    String profileName, [
    String? message,
  ]) => FavoriteToast(
    id: ++_toastCounter,
    type: type,
    profileName: profileName,
    message: message,
  );

  Future<DiscoverResponse> _fetch() =>
      _repository.getProfiles(limit: pageSize, isVip: false);

  static String _message(Object error) => error is ApiException
      ? error.message
      : AppStrings.somethingWentWrong;
}
