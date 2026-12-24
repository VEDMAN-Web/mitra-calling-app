part of 'create_profile_bloc.dart';

enum CreateProfileStatus { loading, loadFailure, ready, saving, saved, failure }

class CreateProfileState extends Equatable {
  const CreateProfileState({
    this.status = CreateProfileStatus.loading,
    this.profile,
    this.avatarPath,
    this.ageText = '',
    this.previewVideoPath,
    this.videoPaths = const [null, null, null],
    this.galleryPaths = const [],
    this.showValidation = false,
    this.error,
    this.isEditing = false,
    this.submitStepLabel,
    this.submitProgress,
    this.profileVideos = const [],
    this.isLoadingVideos = false,
    this.videosLoadError,
    this.isUploadingVideo = false,
    this.videoUploadProgress,
    this.deletingVideoIndex,
    this.previewVideoUrl,
    this.previewVideoStatus,
    this.isUploadingPreviewVideo = false,
    this.previewVideoUploadProgress,
    this.isDeletingPreviewVideo = false,
    this.mediaNotice,
    this.mediaNoticeId = 0,
    this.mediaNoticeIsError = false,
  });

  final CreateProfileStatus status;
  final PartnerProfile? profile;

  /// A newly picked photo, uploaded on save.
  final String? avatarPath;

  /// What the partner typed in the Age field.
  final String ageText;

  /// The one preview-video slot; null if not picked yet.
  final String? previewVideoPath;

  /// Exactly 3 slots; each null until a video is picked for it.
  final List<String?> videoPaths;

  /// 3 to 5 gallery photos.
  final List<String> galleryPaths;

  /// True once Continue was tapped while something was still missing, so
  /// every section shows its error at once instead of one at a time.
  final bool showValidation;
  final String? error;

  /// Set once at the start: opened from My profile, so the one-time media
  /// steps (preview video, videos, gallery) are not asked for again.
  final bool isEditing;

  /// What's uploading right now, shown under the Continue button while
  /// [status] is [CreateProfileStatus.saving]; null once saving finishes.
  final String? submitStepLabel;

  /// 0–1 progress for the step named by [submitStepLabel]; null when the
  /// current step has no byte-level progress to report (e.g. polling).
  final double? submitProgress;

  // Edit-profile video management state.
  final List<PartnerMedia> profileVideos;
  final bool isLoadingVideos;
  final String? videosLoadError;
  final bool isUploadingVideo;
  final double? videoUploadProgress;
  final int? deletingVideoIndex;
  final String? previewVideoUrl;
  final String? previewVideoStatus;
  final bool isUploadingPreviewVideo;
  final double? previewVideoUploadProgress;
  final bool isDeletingPreviewVideo;
  final String? mediaNotice;
  final int mediaNoticeId;
  final bool mediaNoticeIsError;

  bool get hasPreviewVideoUrl =>
      previewVideoUrl != null && previewVideoUrl!.trim().isNotEmpty;

  bool get isMediaBusy =>
      isUploadingVideo ||
      deletingVideoIndex != null ||
      isUploadingPreviewVideo ||
      isDeletingPreviewVideo;

  /// Max gallery photos the server accepts.
  static const int maxGalleryPhotos = 5;
  static const int minGalleryPhotos = 3;
  static const int requiredVideos = 3;

  int? get age => int.tryParse(ageText.trim());
  bool get isAgeValid => age != null && age! >= 18;

  /// What to show under the Age field, or null if it's fine.
  String? get ageError {
    if (!showValidation) return null;
    // When editing, an empty age is left as it was; only a typed one is checked.
    if (isEditing && ageText.trim().isEmpty) return null;
    if (ageText.trim().isEmpty) return AppStrings.ageRequired;
    if (!isAgeValid) return AppStrings.ageMinimum;
    return null;
  }

  bool get isLanguagesValid =>
      profile != null && profile!.languages.isNotEmpty;

  /// What to show under the Languages section, or null if it's fine.
  String? get languageError =>
      (showValidation && !isLanguagesValid) ? AppStrings.languageRequired : null;

  bool get hasPreviewVideo => previewVideoPath != null;
  int get videosPicked => videoPaths.whereType<String>().length;
  bool get videosComplete => videosPicked == requiredVideos;
  bool get galleryValid =>
      galleryPaths.length >= minGalleryPhotos &&
      galleryPaths.length <= maxGalleryPhotos;

  bool get canSubmit =>
      profile != null &&
      profile!.displayName.trim().isNotEmpty &&
      profile!.languages.isNotEmpty &&
      (isEditing
          ? (ageText.trim().isEmpty || isAgeValid)
          : (isAgeValid && galleryValid /* && hasPreviewVideo: hidden */ ));

  static const Object _keep = Object();

  CreateProfileState copyWith({
    CreateProfileStatus? status,
    PartnerProfile? profile,
    Object? avatarPath = _keep,
    String? ageText,
    Object? previewVideoPath = _keep,
    List<String?>? videoPaths,
    List<String>? galleryPaths,
    bool? showValidation,
    String? error,
    Object? submitStepLabel = _keep,
    Object? submitProgress = _keep,
    List<PartnerMedia>? profileVideos,
    bool? isLoadingVideos,
    Object? videosLoadError = _keep,
    bool? isUploadingVideo,
    Object? videoUploadProgress = _keep,
    Object? deletingVideoIndex = _keep,
    Object? previewVideoUrl = _keep,
    Object? previewVideoStatus = _keep,
    bool? isUploadingPreviewVideo,
    Object? previewVideoUploadProgress = _keep,
    bool? isDeletingPreviewVideo,
    Object? mediaNotice = _keep,
    int? mediaNoticeId,
    bool? mediaNoticeIsError,
  }) => CreateProfileState(
    status: status ?? this.status,
    profile: profile ?? this.profile,
    avatarPath: identical(avatarPath, _keep)
        ? this.avatarPath
        : avatarPath as String?,
    ageText: ageText ?? this.ageText,
    previewVideoPath: identical(previewVideoPath, _keep)
        ? this.previewVideoPath
        : previewVideoPath as String?,
    videoPaths: videoPaths ?? this.videoPaths,
    galleryPaths: galleryPaths ?? this.galleryPaths,
    showValidation: showValidation ?? this.showValidation,
    error: error,
    isEditing: isEditing,
    submitStepLabel: identical(submitStepLabel, _keep)
        ? this.submitStepLabel
        : submitStepLabel as String?,
    submitProgress: identical(submitProgress, _keep)
        ? this.submitProgress
        : submitProgress as double?,
    profileVideos: profileVideos ?? this.profileVideos,
    isLoadingVideos: isLoadingVideos ?? this.isLoadingVideos,
    videosLoadError: identical(videosLoadError, _keep)
        ? this.videosLoadError
        : videosLoadError as String?,
    isUploadingVideo: isUploadingVideo ?? this.isUploadingVideo,
    videoUploadProgress: identical(videoUploadProgress, _keep)
        ? this.videoUploadProgress
        : videoUploadProgress as double?,
    deletingVideoIndex: identical(deletingVideoIndex, _keep)
        ? this.deletingVideoIndex
        : deletingVideoIndex as int?,
    previewVideoUrl: identical(previewVideoUrl, _keep)
        ? this.previewVideoUrl
        : previewVideoUrl as String?,
    previewVideoStatus: identical(previewVideoStatus, _keep)
        ? this.previewVideoStatus
        : previewVideoStatus as String?,
    isUploadingPreviewVideo:
        isUploadingPreviewVideo ?? this.isUploadingPreviewVideo,
    previewVideoUploadProgress: identical(previewVideoUploadProgress, _keep)
        ? this.previewVideoUploadProgress
        : previewVideoUploadProgress as double?,
    isDeletingPreviewVideo:
        isDeletingPreviewVideo ?? this.isDeletingPreviewVideo,
    mediaNotice: identical(mediaNotice, _keep)
        ? this.mediaNotice
        : mediaNotice as String?,
    mediaNoticeId: mediaNoticeId ?? this.mediaNoticeId,
    mediaNoticeIsError: mediaNoticeIsError ?? this.mediaNoticeIsError,
  );

  @override
  List<Object?> get props => [
    status,
    profile,
    avatarPath,
    ageText,
    previewVideoPath,
    videoPaths,
    galleryPaths,
    showValidation,
    error,
    isEditing,
    submitStepLabel,
    submitProgress,
    profileVideos,
    isLoadingVideos,
    videosLoadError,
    isUploadingVideo,
    videoUploadProgress,
    deletingVideoIndex,
    previewVideoUrl,
    previewVideoStatus,
    isUploadingPreviewVideo,
    previewVideoUploadProgress,
    isDeletingPreviewVideo,
    mediaNotice,
    mediaNoticeId,
    mediaNoticeIsError,
  ];
}
