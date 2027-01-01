import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../data/models/favorite_toast.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/safety_repository.dart';

part 'profile_details_event.dart';
part 'profile_details_state.dart';

class ProfileDetailsBloc
    extends Bloc<ProfileDetailsEvent, ProfileDetailsState> {
  ProfileDetailsBloc({
    required ProfileModel profile,
    required DiscoverRepository repository,
    SafetyRepository? safetyRepository,
    Stream<PartnerStatusChange>? statusChanges,
    Stream<void>? reconnected,
  }) : _repository = repository,
       _safetyRepository = safetyRepository,
       super(ProfileDetailsState(profile: profile)) {
    on<ProfileDetailsRequested>(_onRequested);
    on<ProfileFavoriteToggled>(_onFavoriteToggled);
    on<ProfileDetailsStatusChanged>(_onStatusChanged);
    on<ProfileDetailsStatusResynced>(_onStatusResynced);
    on<ProfileDetailsBlockStatusChanged>(
      (event, emit) => emit(
        state.copyWith(
          profile: state.profile.copyWith(isBlocked: event.isBlocked),
        ),
      ),
    );
    _subscriptions = [
      ?statusChanges?.listen((c) {
        if (c.partnerId == profile.id) {
          add(ProfileDetailsStatusChanged(c.isOnline));
        }
      }),
      ?reconnected?.listen((_) => add(const ProfileDetailsStatusResynced())),
      ?safetyRepository?.blockChanges.listen((change) {
        if (change.partnerId == profile.id) {
          add(ProfileDetailsBlockStatusChanged(change.isBlocked));
        }
      }),
    ];
  }

  late final List<StreamSubscription<Object?>> _subscriptions;

  /// `partner:status_changed` for this partner: the dot / pill updates live.
  void _onStatusChanged(
    ProfileDetailsStatusChanged event,
    Emitter<ProfileDetailsState> emit,
  ) {
    if (state.profile.isOnline == event.isOnline) return;
    emit(
      state.copyWith(profile: state.profile.copyWith(isOnline: event.isOnline)),
    );
  }

  /// Back online after a socket drop: nothing is replayed, so the status is
  /// read again (only the status; the rest of the screen stays).
  Future<void> _onStatusResynced(
    ProfileDetailsStatusResynced event,
    Emitter<ProfileDetailsState> emit,
  ) async {
    if (!state.isLoaded || _loading) return;
    try {
      final response = await _repository.getPartnerDetails(state.profile.id);
      emit(
        state.copyWith(
          profile: state.profile.copyWith(isOnline: response.profile.isOnline),
        ),
      );
    } catch (_) {
      // The status stays as it was; live events keep it current.
    }
  }

  @override
  Future<void> close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    return super.close();
  }

  final DiscoverRepository _repository;
  final SafetyRepository? _safetyRepository;
  int _toastCounter = 0;

  /// Guards against duplicate details requests (e.g. repeated retry taps).
  bool _loading = false;

  /// Loads the partner's full profile from `GET /api/discover/{id}`. The
  /// profile passed in from Discover only supplies the id (and the photo
  /// shown while loading); everything on screen comes from this response.
  Future<void> _onRequested(
    ProfileDetailsRequested event,
    Emitter<ProfileDetailsState> emit,
  ) async {
    if (_loading || state.status == ProfileDetailsStatus.loaded) return;
    _loading = true;
    if (state.status != ProfileDetailsStatus.loading) {
      emit(state.copyWith(status: ProfileDetailsStatus.loading));
    }
    try {
      final response = await _repository.getPartnerDetails(state.profile.id);
      _safetyRepository?.notePartnerBlocked(
        response.profile.id,
        response.profile.isBlocked,
      );
      emit(
        state.copyWith(
          profile: response.profile,
          status: ProfileDetailsStatus.loaded,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: ProfileDetailsStatus.failure,
          errorMessage: e is ApiException
              ? e.message
              : AppStrings.somethingWentWrong,
        ),
      );
    } finally {
      _loading = false;
    }
  }

  /// Same rules as the Discover grid: flip at once, settle on the server's
  /// answer, revert on failure, ignore taps while a request is running.
  Future<void> _onFavoriteToggled(
    ProfileFavoriteToggled event,
    Emitter<ProfileDetailsState> emit,
  ) async {
    // The real favorite state is only known once the details are loaded.
    if (state.favoritePending || !state.isLoaded) return;
    final before = state.profile;
    emit(
      state.copyWith(
        profile: before.copyWith(isFavorited: !before.isFavorited),
        favoritePending: true,
      ),
    );

    try {
      final isFavorited = await _repository.toggleFavorite(before.id);
      emit(
        state.copyWith(
          profile: before.copyWith(isFavorited: isFavorited),
          favoritePending: false,
          toast: _toast(
            isFavorited ? FavoriteToastType.added : FavoriteToastType.removed,
            before.name,
          ),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          profile: before,
          favoritePending: false,
          toast: _toast(
            FavoriteToastType.failed,
            before.name,
            e is ApiException
                ? e.message
                : AppStrings.somethingWentWrong,
          ),
        ),
      );
    }
  }

  /// Completes when no favorite request is running (or after a short wait),
  /// so the final state can be handed back to the Discover grid.
  Future<void> settle() async {
    if (!state.favoritePending) return;
    await stream
        .firstWhere((s) => !s.favoritePending)
        .timeout(const Duration(seconds: 3), onTimeout: () => state);
  }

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
}
