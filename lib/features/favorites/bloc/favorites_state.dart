part of 'favorites_bloc.dart';

enum FavoritesStatus { initial, loading, success, failure }

class FavoritesState extends Equatable {
  const FavoritesState({
    this.status = FavoritesStatus.initial,
    this.profiles = const [],
    this.page = 0,
    this.total,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
    this.isRefreshing = false,
    this.errorMessage,
    this.changes = const {},
  });

  final FavoritesStatus status;
  final List<ProfileModel> profiles;

  /// Last page loaded successfully.
  final int page;

  /// Server-side number of favorites (all pages).
  final int? total;
  final bool hasMore;
  final bool isLoadingMore;
  final bool loadMoreFailed;
  final bool isRefreshing;
  final String? errorMessage;

  /// `{profileId: isFavorited}` for hearts changed from inside this screen.
  final Map<String, bool> changes;

  bool get isLoading =>
      status == FavoritesStatus.loading || status == FavoritesStatus.initial;
  bool get isEmpty => status == FavoritesStatus.success && profiles.isEmpty;

  FavoritesState copyWith({
    FavoritesStatus? status,
    List<ProfileModel>? profiles,
    int? page,
    int? total,
    bool? hasMore,
    bool? isLoadingMore,
    bool? loadMoreFailed,
    bool? isRefreshing,
    String? errorMessage,
    Map<String, bool>? changes,
  }) => FavoritesState(
    status: status ?? this.status,
    profiles: profiles ?? this.profiles,
    page: page ?? this.page,
    total: total ?? this.total,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    errorMessage: errorMessage,
    changes: changes ?? this.changes,
  );

  @override
  List<Object?> get props => [
    status,
    profiles,
    page,
    total,
    hasMore,
    isLoadingMore,
    loadMoreFailed,
    isRefreshing,
    errorMessage,
    changes,
  ];
}
