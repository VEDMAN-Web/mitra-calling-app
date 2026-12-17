part of 'discover_bloc.dart';

enum DiscoverStatus { initial, loading, success, failure }

class DiscoverState extends Equatable {
  const DiscoverState({
    this.status = DiscoverStatus.initial,
    this.profiles = const [],
    this.archivedProfiles = const [],
    this.hasMore = false,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
    this.isRefreshing = false,
    this.errorMessage,
    this.favoritePending = const {},
    this.toast,
  });

  final DiscoverStatus status;
  final List<ProfileModel> profiles;

  /// Partner profiles moved to Archive after all their videos were watched.
  final List<ProfileModel> archivedProfiles;
  final bool hasMore;
  final bool isLoadingMore;
  final bool loadMoreFailed;
  final bool isRefreshing;
  final String? errorMessage;

  /// Profile ids whose favorite request is in flight.
  final Set<String> favoritePending;
  final FavoriteToast? toast;

  bool get isLoading =>
      status == DiscoverStatus.loading || status == DiscoverStatus.initial;
  bool get isEmpty => status == DiscoverStatus.success && profiles.isEmpty;

  DiscoverState copyWith({
    DiscoverStatus? status,
    List<ProfileModel>? profiles,
    List<ProfileModel>? archivedProfiles,
    bool? hasMore,
    bool? isLoadingMore,
    bool? loadMoreFailed,
    bool? isRefreshing,
    String? errorMessage,
    Set<String>? favoritePending,
    FavoriteToast? toast,
  }) => DiscoverState(
    status: status ?? this.status,
    profiles: profiles ?? this.profiles,
    archivedProfiles: archivedProfiles ?? this.archivedProfiles,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    errorMessage: errorMessage,
    favoritePending: favoritePending ?? this.favoritePending,
    toast: toast ?? this.toast,
  );

  @override
  List<Object?> get props => [
    status,
    profiles,
    archivedProfiles,
    hasMore,
    isLoadingMore,
    loadMoreFailed,
    isRefreshing,
    errorMessage,
    favoritePending,
    toast,
  ];
}
