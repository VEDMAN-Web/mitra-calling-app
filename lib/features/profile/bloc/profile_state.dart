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
  ];
}
