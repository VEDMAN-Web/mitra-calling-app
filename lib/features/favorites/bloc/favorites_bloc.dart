import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../data/models/favorites_response.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/safety_repository.dart';

part 'favorites_event.dart';
part 'favorites_state.dart';

class FavoritesBloc extends Bloc<FavoritesEvent, FavoritesState> {
  FavoritesBloc({
    required DiscoverRepository repository,
    Stream<PartnerStatusChange>? statusChanges,
    Stream<BlockStatusChange>? blockChanges,
    Stream<void>? reconnected,
  }) : _repository = repository,
       super(const FavoritesState()) {
    on<FavoritesLoaded>(_onLoaded);
    on<FavoritesRefreshed>(_onRefreshed);
    on<FavoritesLoadMore>(_onLoadMore);
    on<FavoriteProfileSynced>(_onSynced);
    on<FavoritesPartnerStatusChanged>(_onPartnerStatusChanged);
    on<FavoritesPartnerBlockChanged>(_onPartnerBlockChanged);
    _subscriptions = [
      ?statusChanges?.listen(
        (c) => add(FavoritesPartnerStatusChanged(c.partnerId, c.isOnline)),
      ),
      ?blockChanges?.listen(
        (c) => add(FavoritesPartnerBlockChanged(c.partnerId, c.isBlocked)),
      ),
      ?reconnected?.listen((_) {
        if (state.status == FavoritesStatus.success) {
          add(const FavoritesRefreshed());
        }
      }),
    ];
  }

  void _onPartnerBlockChanged(
    FavoritesPartnerBlockChanged event,
    Emitter<FavoritesState> emit,
  ) {
    if (state.profiles.every(
      (p) => p.id != event.partnerId || p.isBlocked == event.isBlocked,
    )) {
      return;
    }
    emit(
      state.copyWith(
        profiles: [
          for (final p in state.profiles)
            p.id == event.partnerId
                ? p.copyWith(isBlocked: event.isBlocked)
                : p,
        ],
      ),
    );
  }

  late final List<StreamSubscription<Object?>> _subscriptions;

  /// `partner:status_changed` for a favorite: its dot updates live.
  void _onPartnerStatusChanged(
    FavoritesPartnerStatusChanged event,
    Emitter<FavoritesState> emit,
  ) {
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

  @override
  Future<void> close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    return super.close();
  }

  static const int pageSize = 10;

  final DiscoverRepository _repository;

  Future<FavoritesResponse> _fetch(int page) =>
      _repository.getFavorites(page: page, limit: pageSize);

  Future<void> _onLoaded(
    FavoritesLoaded event,
    Emitter<FavoritesState> emit,
  ) async {
    if (state.status == FavoritesStatus.loading) return;
    emit(const FavoritesState(status: FavoritesStatus.loading));
    try {
      final response = await _fetch(1);
      emit(
        FavoritesState(
          status: FavoritesStatus.success,
          profiles: _unique(response.profiles),
          page: 1,
          total: response.total,
          hasMore: response.hasMore,
        ),
      );
    } catch (e) {
      emit(
        FavoritesState(
          status: FavoritesStatus.failure,
          errorMessage: _message(e),
        ),
      );
    }
  }

  Future<void> _onRefreshed(
    FavoritesRefreshed event,
    Emitter<FavoritesState> emit,
  ) async {
    if (state.isRefreshing || state.status == FavoritesStatus.loading) return;
    emit(state.copyWith(isRefreshing: true, loadMoreFailed: false));
    try {
      final response = await _fetch(1);
      emit(
        FavoritesState(
          status: FavoritesStatus.success,
          profiles: _unique(response.profiles),
          page: 1,
          total: response.total,
          hasMore: response.hasMore,
          changes: state.changes,
        ),
      );
    } catch (e) {
      // Keep what is on screen and report the error.
      emit(
        state.copyWith(
          isRefreshing: false,
          status: state.profiles.isEmpty ? FavoritesStatus.failure : null,
          errorMessage: _message(e),
        ),
      );
    }
  }

  Future<void> _onLoadMore(
    FavoritesLoadMore event,
    Emitter<FavoritesState> emit,
  ) async {
    if (state.status != FavoritesStatus.success ||
        !state.hasMore ||
        state.isLoadingMore ||
        state.isRefreshing) {
      return;
    }
    emit(state.copyWith(isLoadingMore: true, loadMoreFailed: false));
    final nextPage = state.page + 1;
    try {
      final response = await _fetch(nextPage);
      final known = {for (final p in state.profiles) p.id};
      emit(
        state.copyWith(
          profiles: [
            ...state.profiles,
            for (final p in _unique(response.profiles))
              if (!known.contains(p.id)) p,
          ],
          page: nextPage,
          total: response.total,
          hasMore: response.hasMore,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      emit(state.copyWith(isLoadingMore: false, loadMoreFailed: true));
    }
  }

  void _onSynced(FavoriteProfileSynced event, Emitter<FavoritesState> emit) {
    final p = event.profile;
    final index = state.profiles.indexWhere((e) => e.id == p.id);
    if (index < 0) return;
    final changes = {...state.changes, p.id: p.isFavorited};
    if (p.isFavorited) {
      emit(
        state.copyWith(
          profiles: [...state.profiles]..[index] = p,
          changes: changes,
        ),
      );
    } else {
      // No longer a favorite: it leaves the list (and the total).
      final total = state.total;
      emit(
        state.copyWith(
          profiles: [...state.profiles]..removeAt(index),
          total: total == null ? null : (total - 1).clamp(0, total),
          changes: changes,
        ),
      );
    }
  }

  List<ProfileModel> _unique(List<ProfileModel> list) {
    final seen = <String>{};
    return [
      for (final p in list)
        if (seen.add(p.id)) p,
    ];
  }

  String _message(Object e) =>
      e is ApiException ? e.message : AppStrings.somethingWentWrong;
}
