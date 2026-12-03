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

  /// Max gallery photos the server accepts.
  static const int maxGalleryPhotos = 5;
  static const int minGalleryPhotos = 3;
  static const int requiredVideos = 3;

  int? get age => int.tryParse(ageText.trim());
  bool get isAgeValid => age != null && age! >= 18;

  /// What to show under the Age field, or null if it's fine.
  String? get ageError {
    if (isEditing || !showValidation) return null;
    if (ageText.trim().isEmpty) return AppStrings.ageRequired;
    if (!isAgeValid) return AppStrings.ageMinimum;
    return null;
  }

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
      (isEditing ||
          (isAgeValid && hasPreviewVideo && videosComplete && galleryValid));

  static const Object _keep = Object();

  CreateProfileState copyWith({
    CreateProfileStatus? status,
    PartnerProfile? profile,
    String? avatarPath,
    String? ageText,
    Object? previewVideoPath = _keep,
    List<String?>? videoPaths,
    List<String>? galleryPaths,
    bool? showValidation,
    String? error,
  }) => CreateProfileState(
    status: status ?? this.status,
    profile: profile ?? this.profile,
    avatarPath: avatarPath ?? this.avatarPath,
    ageText: ageText ?? this.ageText,
    previewVideoPath: identical(previewVideoPath, _keep)
        ? this.previewVideoPath
        : previewVideoPath as String?,
    videoPaths: videoPaths ?? this.videoPaths,
    galleryPaths: galleryPaths ?? this.galleryPaths,
    showValidation: showValidation ?? this.showValidation,
    error: error,
    isEditing: isEditing,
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
  ];
}
