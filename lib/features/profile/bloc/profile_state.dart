part of 'profile_bloc.dart';

class ProfileState extends Equatable {
  const ProfileState({
    this.profile,
    this.summary,
    this.isRefreshing = false,
    this.error,
    this.isLoggingOut = false,
    this.logoutError,
    this.loggedOut = false,
    this.isUploading = false,
    this.isUploadingReel = false,
    this.uploadProgress,
    this.uploadError,
    this.uploadDone = 0,
  });

  final PartnerProfile? profile;
  final DashboardSummary? summary;
  final bool isRefreshing;
  final String? error;

  /// The logout request is in flight.
  final bool isLoggingOut;

  /// Why the last logout attempt failed; the session was kept.
  final String? logoutError;
  final bool loggedOut;

  /// A post or reel upload is running; [uploadProgress] is 0–1 or null.
  final bool isUploading;
  final bool isUploadingReel;
  final double? uploadProgress;
  final String? uploadError;

  /// Bumped on every successful upload so the UI can react once.
  final int uploadDone;

  bool get hasData => profile != null && summary != null;
  bool get isLoading => !hasData && error == null;

  static const Object _keep = Object();

  ProfileState copyWith({
    PartnerProfile? profile,
    DashboardSummary? summary,
    bool? isRefreshing,
    Object? error = _keep,
    bool? isLoggingOut,
    Object? logoutError = _keep,
    bool? loggedOut,
    bool? isUploading,
    bool? isUploadingReel,
    Object? uploadProgress = _keep,
    Object? uploadError = _keep,
    int? uploadDone,
  }) => ProfileState(
    profile: profile ?? this.profile,
    summary: summary ?? this.summary,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    error: identical(error, _keep) ? this.error : error as String?,
    isLoggingOut: isLoggingOut ?? this.isLoggingOut,
    logoutError: identical(logoutError, _keep)
        ? this.logoutError
        : logoutError as String?,
    loggedOut: loggedOut ?? this.loggedOut,
    isUploading: isUploading ?? this.isUploading,
    isUploadingReel: isUploadingReel ?? this.isUploadingReel,
    uploadProgress: identical(uploadProgress, _keep)
        ? this.uploadProgress
        : uploadProgress as double?,
    uploadError: identical(uploadError, _keep)
        ? this.uploadError
        : uploadError as String?,
    uploadDone: uploadDone ?? this.uploadDone,
  );

  @override
  List<Object?> get props => [
    profile,
    summary,
    isRefreshing,
    error,
    isLoggingOut,
    logoutError,
    loggedOut,
    isUploading,
    isUploadingReel,
    uploadProgress,
    uploadError,
    uploadDone,
  ];
}
