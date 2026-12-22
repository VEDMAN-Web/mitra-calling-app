import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/partner_repository.dart';

part 'create_profile_event.dart';
part 'create_profile_state.dart';

class CreateProfileBloc extends Bloc<CreateProfileEvent, CreateProfileState> {
  CreateProfileBloc({
    required this._repository,
    bool isEditing = false,
    this.pollInterval = const Duration(seconds: 2),
    this.pollTimeout = const Duration(minutes: 5),
  }) : super(CreateProfileState(isEditing: isEditing)) {
    on<CreateProfileStarted>(_onStarted);
    on<CreateProfileNameChanged>(
      (e, emit) => _edit(emit, (p) => p.copyWith(displayName: e.name)),
    );
    on<CreateProfileAboutChanged>(
      (e, emit) => _edit(emit, (p) => p.copyWith(about: e.about)),
    );
    on<CreateProfileLanguageToggled>(_onLanguageToggled);
    on<CreateProfileAvatarPicked>(
      (e, emit) => emit(
        state.copyWith(avatarPath: e.path, status: CreateProfileStatus.ready),
      ),
    );
    on<CreateProfileAgeChanged>(
      (e, emit) => emit(state.copyWith(ageText: e.text)),
    );
    on<CreateProfilePreviewVideoPicked>(
      (e, emit) => emit(state.copyWith(previewVideoPath: e.path)),
    );
    on<CreateProfileVideoPicked>(_onVideoPicked);
    on<CreateProfileGalleryPicked>(_onGalleryPicked);
    on<CreateProfileGalleryPhotoRemoved>(_onGalleryPhotoRemoved);
    on<CreateProfileSubmitted>(_onSubmitted);
  }

  final PartnerRepository _repository;

  /// How often to re-check the preview video's encoding status.
  final Duration pollInterval;

  /// How long to poll before giving up and reporting a timeout.
  final Duration pollTimeout;

  Future<void> _onStarted(
    CreateProfileStarted event,
    Emitter<CreateProfileState> emit,
  ) async {
    emit(state.copyWith(status: CreateProfileStatus.loading));
    try {
      final profile = await _repository.fetchProfile();
      emit(
        state.copyWith(
          status: CreateProfileStatus.ready,
          profile: profile,
          ageText: profile.age == null ? '' : '${profile.age}',
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: CreateProfileStatus.loadFailure,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }

  void _edit(
    Emitter<CreateProfileState> emit,
    PartnerProfile Function(PartnerProfile) change,
  ) {
    final profile = state.profile;
    if (profile == null) return;
    emit(
      state.copyWith(
        status: CreateProfileStatus.ready,
        profile: change(profile),
      ),
    );
  }

  void _onLanguageToggled(
    CreateProfileLanguageToggled event,
    Emitter<CreateProfileState> emit,
  ) {
    _edit(emit, (p) {
      final languages = [...p.languages];
      if (!languages.remove(event.language)) languages.add(event.language);
      return p.copyWith(languages: languages);
    });
  }

  void _onVideoPicked(
    CreateProfileVideoPicked event,
    Emitter<CreateProfileState> emit,
  ) {
    final slots = [...state.videoPaths];
    if (event.slot < 0 || event.slot >= slots.length) return;
    slots[event.slot] = event.path;
    emit(state.copyWith(videoPaths: slots));
  }

  void _onGalleryPicked(
    CreateProfileGalleryPicked event,
    Emitter<CreateProfileState> emit,
  ) {
    final room =
        CreateProfileState.maxGalleryPhotos - state.galleryPaths.length;
    if (room <= 0) return;
    emit(
      state.copyWith(
        galleryPaths: [...state.galleryPaths, ...event.paths.take(room)],
      ),
    );
  }

  void _onGalleryPhotoRemoved(
    CreateProfileGalleryPhotoRemoved event,
    Emitter<CreateProfileState> emit,
  ) {
    final photos = [...state.galleryPaths];
    if (event.index < 0 || event.index >= photos.length) return;
    photos.removeAt(event.index);
    emit(state.copyWith(galleryPaths: photos));
  }

  Future<void> _onSubmitted(
    CreateProfileSubmitted event,
    Emitter<CreateProfileState> emit,
  ) async {
    final profile = state.profile;
    if (profile == null || state.status == CreateProfileStatus.saving) return;
    if (!state.canSubmit) {
      // Reveals every missing-field message at once instead of the button
      // just staying disabled with no explanation.
      emit(state.copyWith(showValidation: true));
      return;
    }
    final hasAvatarUpload = state.avatarPath != null;
    emit(
      state.copyWith(
        status: CreateProfileStatus.saving,
        submitStepLabel: hasAvatarUpload ? AppStrings.checkingPhoto : null,
        submitProgress: hasAvatarUpload ? 0.0 : null,
      ),
    );
    var avatarSaved = !hasAvatarUpload;
    PartnerProfile? savedProfile;
    try {
      // The profile only counts as created once every step below succeeds;
      // the first failure stops the rest and nothing partial is kept.
      final saved = await _repository.updateProfile(
        name: profile.displayName,
        languages: profile.languages,
        bio: profile.about,
        age: state.isAgeValid ? state.age : null,
        avatarPath: state.avatarPath,
        onAvatarProgress: hasAvatarUpload
            ? (sent, total) => emit(
                state.copyWith(
                  submitStepLabel: AppStrings.checkingPhoto,
                  submitProgress: (total <= 0 || sent >= total)
                      ? null
                      : sent / total,
                ),
              )
            : null,
      );
      savedProfile = saved;
      avatarSaved = true;
      if (!state.isEditing) {
        // Preview video / reel hidden from this flow:
        // await _uploadPreviewVideoAndWait(state.previewVideoPath!, emit);
        emit(
          state.copyWith(
            submitStepLabel: AppStrings.uploadingGalleryPhotos,
            submitProgress: 0.0,
          ),
        );
        await _repository.uploadGalleryPhotos(
          state.galleryPaths,
          onProgress: (sent, total) => emit(
            state.copyWith(
              submitStepLabel: AppStrings.uploadingGalleryPhotos,
              submitProgress: (total <= 0 || sent >= total)
                  ? null
                  : sent / total,
            ),
          ),
        );
      }
      emit(
        state.copyWith(
          status: CreateProfileStatus.saved,
          profile: saved,
          avatarPath: null,
          submitStepLabel: null,
          submitProgress: null,
        ),
      );
    } catch (e) {
      final rejected = e is ApiException && e.isContentRejected;
      // If the newly picked avatar was rejected (422), drop it so the old
      // saved avatar remains on screen. If avatar succeeded before a later
      // step failed, keep the updated profile and clear avatarPath too.
      final clearAvatar = avatarSaved || (rejected && hasAvatarUpload);
      emit(
        state.copyWith(
          status: CreateProfileStatus.failure,
          profile: savedProfile,
          avatarPath: clearAvatar ? null : state.avatarPath,
          previewVideoPath: rejected ? null : state.previewVideoPath,
          error: ApiException.messageOf(e),
          submitStepLabel: null,
          submitProgress: null,
        ),
      );
    }
  }

  /// Uploads the preview clip; a `FAILED` status in the response is
  /// surfaced as an error like any other failed step.
  Future<void> _uploadPreviewVideoAndWait(
    String path,
    Emitter<CreateProfileState> emit,
  ) async {
    emit(
      state.copyWith(
        submitStepLabel: AppStrings.uploadingPreviewVideo,
        submitProgress: 0.0,
      ),
    );
    var status = await _repository.uploadPreviewVideo(
      path,
      onProgress: (sent, total) => emit(
        state.copyWith(
          submitStepLabel: AppStrings.uploadingPreviewVideo,
          submitProgress: (total <= 0 || sent >= total) ? null : sent / total,
        ),
      ),
    );
    // The upload call is the whole client-side job: the server encodes the
    // clip in the background, so there is nothing to wait on here.
    if (status == 'FAILED') {
      throw const ApiException(AppStrings.previewVideoFailed);
    }
  }
}
