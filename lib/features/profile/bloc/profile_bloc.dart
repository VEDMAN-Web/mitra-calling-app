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
    on<ProfileDeleteAccountRequested>(_onDeleteAccountRequested);
    on<ProfileMediaUploadRequested>(_onMediaUpload);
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

  Future<void> _onMediaUpload(
    ProfileMediaUploadRequested event,
    Emitter<ProfileState> emit,
  ) async {
    if (state.isUploading || event.paths.isEmpty) return;
    emit(
      state.copyWith(
        isUploading: true,
        isUploadingReel: event.isReel,
        uploadProgress: null,
        uploadError: null,
      ),
    );
    void progress(int sent, int total) => emit(
      state.copyWith(
        uploadProgress: (total <= 0 || sent >= total) ? null : sent / total,
      ),
    );
    try {
      if (event.isReel) {
        await _repository.uploadReel(event.paths.first, onProgress: progress);
      } else {
        await _repository.uploadGalleryPhotos(
          event.paths,
          onProgress: progress,
        );
      }
    } catch (e) {
      emit(
        state.copyWith(
          isUploading: false,
          isUploadingReel: false,
          uploadProgress: null,
          uploadError: ApiException.messageOf(e),
        ),
      );
      return;
    }
    // The upload worked; a failed refresh only means the grid updates on the
    // next pull-to-refresh, so it is not reported as an upload failure.
    PartnerProfile? fresh;
    try {
      fresh = await _repository.fetchProfile();
    } catch (_) {}
    emit(
      state.copyWith(
        profile: fresh,
        isUploading: false,
        isUploadingReel: false,
        uploadProgress: null,
        uploadDone: state.uploadDone + 1,
      ),
    );
  }

  Future<void> _onLogoutRequested(
    ProfileLogoutRequested event,
    Emitter<ProfileState> emit,
  ) => _endSession(emit, _auth.logout);

  Future<void> _onDeleteAccountRequested(
    ProfileDeleteAccountRequested event,
    Emitter<ProfileState> emit,
  ) => _endSession(emit, _auth.deleteAccount);

  Future<void> _endSession(
    Emitter<ProfileState> emit,
    Future<void> Function() request,
  ) async {
    // Ignore repeat taps while a request is running or after logging out.
    if (state.isLoggingOut || state.loggedOut) return;
    emit(state.copyWith(isLoggingOut: true, logoutError: null));
    try {
      await request();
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
