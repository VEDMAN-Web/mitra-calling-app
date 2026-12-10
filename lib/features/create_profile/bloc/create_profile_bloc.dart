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
    this.pollInterval = const Duration(milliseconds: 300),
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
    emit(
      state.copyWith(
        status: CreateProfileStatus.saving,
        submitStepLabel: null,
        submitProgress: null,
      ),
    );
    try {
      // The profile only counts as created once every step below succeeds;
      // the first failure stops the rest and nothing partial is kept.
      final saved = await _repository.updateProfile(
        name: profile.displayName,
        languages: profile.languages,
        bio: profile.about,
        avatarPath: state.avatarPath,
      );
      if (!state.isEditing) {
        await _uploadPreviewVideoAndWait(state.previewVideoPath!, emit);
        emit(
          state.copyWith(
            submitStepLabel: AppStrings.uploadingProfileVideos,
            submitProgress: 0.0,
          ),
        );
        await _repository.uploadProfileVideos(
          state.videoPaths.whereType<String>().toList(),
          onProgress: (sent, total) => emit(
            state.copyWith(
              submitStepLabel: AppStrings.uploadingProfileVideos,
              submitProgress: total <= 0 ? null : sent / total,
            ),
          ),
        );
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
              submitProgress: total <= 0 ? null : sent / total,
            ),
          ),
        );
      }
      emit(
        state.copyWith(
          status: CreateProfileStatus.saved,
          profile: saved,
          submitStepLabel: null,
          submitProgress: null,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: CreateProfileStatus.failure,
          error: ApiException.messageOf(e),
          submitStepLabel: null,
          submitProgress: null,
        ),
      );
    }
  }

  /// Uploads the preview clip, then — since encoding happens on the
  /// server after the upload call returns — polls the partner's own
  /// record until it reports `READY` (success), `FAILED` (surfaced as an
  /// error, same as any other failed step), or [pollTimeout] passes.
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
          submitProgress: total <= 0 ? null : sent / total,
        ),
      ),
    );
    if (status == 'READY') return;
    if (status == 'FAILED') {
      throw const ApiException(AppStrings.previewVideoFailed);
    }
    emit(
      state.copyWith(
        submitStepLabel: AppStrings.processingPreviewVideo,
        submitProgress: null,
      ),
    );
    final deadline = DateTime.now().add(pollTimeout);
    while (true) {
      await Future<void>.delayed(pollInterval);
      if (isClosed) return;
      status = await _repository.fetchPreviewVideoStatus() ?? status;
      if (status == 'READY') return;
      if (status == 'FAILED') {
        throw const ApiException(AppStrings.previewVideoFailed);
      }
      if (DateTime.now().isAfter(deadline)) {
        throw const ApiException(AppStrings.previewVideoTimedOut);
      }
    }
  }
}
