part of 'dashboard_bloc.dart';

class DashboardState extends Equatable {
  const DashboardState({
    this.profile,
    this.summary,
    this.gifts,
    this.isOnline = false,
    this.isRefreshing = false,
    this.isToggling = false,
    this.error,
    this.actionError,
    this.actionErrorId = 0,
    this.toggleCount = 0,
  });

  final PartnerProfile? profile;
  final DashboardSummary? summary;
  final GiftSummary? gifts;
  final bool isOnline;
  final bool isRefreshing;
  final bool isToggling;

  /// Loading the dashboard failed.
  final String? error;

  /// Going online/offline failed; [actionErrorId] makes each one show once.
  final String? actionError;
  final int actionErrorId;

  /// Bumped after each successful online/offline change.
  final int toggleCount;

  bool get isLoading => summary == null && error == null;

  static const Object _keep = Object();

  DashboardState copyWith({
    PartnerProfile? profile,
    DashboardSummary? summary,
    GiftSummary? gifts,
    bool? isOnline,
    bool? isRefreshing,
    bool? isToggling,
    Object? error = _keep,
    String? actionError,
    int? actionErrorId,
    int? toggleCount,
  }) => DashboardState(
    profile: profile ?? this.profile,
    summary: summary ?? this.summary,
    gifts: gifts ?? this.gifts,
    isOnline: isOnline ?? this.isOnline,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    isToggling: isToggling ?? this.isToggling,
    error: identical(error, _keep) ? this.error : error as String?,
    actionError: actionError ?? this.actionError,
    actionErrorId: actionErrorId ?? this.actionErrorId,
    toggleCount: toggleCount ?? this.toggleCount,
  );

  @override
  List<Object?> get props => [
    profile,
    summary,
    gifts,
    isOnline,
    isRefreshing,
    isToggling,
    error,
    actionError,
    actionErrorId,
    toggleCount,
  ];
}
