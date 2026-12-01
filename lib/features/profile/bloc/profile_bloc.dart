import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/earnings_models.dart';
import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/partner_repository.dart';

part 'profile_event.dart';
part 'profile_state.dart';

class ProfileBloc extends Bloc<ProfileEvent, ProfileState> {
  ProfileBloc({
    required this._repository,
    required AuthRepository authRepository,
  }) : _auth = authRepository,
       super(const ProfileState()) {
    // Also used to refresh after Edit profile returns, and to retry.
    on<ProfileStarted>(_onStarted);
    on<ProfileLogoutRequested>(_onLogoutRequested);
  }

  final PartnerRepository _repository;
  final AuthRepository _auth;

  Future<void> _onStarted(
    ProfileStarted event,
    Emitter<ProfileState> emit,
  ) async {
    if (state.isRefreshing) return;
    emit(state.copyWith(isRefreshing: true, error: null));
    try {
      final profile = _repository.fetchProfile();
      final summary = _repository.fetchDashboard();
      await Future.wait([profile, summary]);
      emit(
        state.copyWith(
          profile: await profile,
          summary: await summary,
          isRefreshing: false,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(isRefreshing: false, error: ApiException.messageOf(e)),
      );
    }
  }

  Future<void> _onLogoutRequested(
    ProfileLogoutRequested event,
    Emitter<ProfileState> emit,
  ) async {
    // Ignore repeat taps while a request is running or after logging out.
    if (state.isLoggingOut || state.loggedOut) return;
    emit(state.copyWith(isLoggingOut: true, logoutError: null));
    try {
      await _auth.logout();
      emit(state.copyWith(isLoggingOut: false, loggedOut: true));
    } catch (e) {
      // The session is kept so the partner stays signed in.
      emit(
        state.copyWith(
          isLoggingOut: false,
          logoutError: ApiException.messageOf(e),
        ),
      );
    }
  }
}
