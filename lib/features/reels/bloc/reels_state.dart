part of 'reels_bloc.dart';

enum ReelsStatus { initial, loading, success, failure }

class ReelsState extends Equatable {
  const ReelsState({
    this.status = ReelsStatus.initial,
    this.reels = const [],
    this.hasMore = false,
    this.isLoadingMore = false,
    this.errorMessage,
    this.favoritePending = const {},
    this.toast,
  });

  final ReelsStatus status;
  final List<ReelModel> reels;
  final bool hasMore;
  final bool isLoadingMore;
  final String? errorMessage;

  /// Partner ids whose favorite request is in flight.
  final Set<String> favoritePending;
  final FavoriteToast? toast;

  bool get isEmpty => status == ReelsStatus.success && reels.isEmpty;

  ReelsState copyWith({
    ReelsStatus? status,
    List<ReelModel>? reels,
    bool? hasMore,
    bool? isLoadingMore,
    String? errorMessage,
    Set<String>? favoritePending,
    FavoriteToast? toast,
  }) => ReelsState(
    status: status ?? this.status,
    reels: reels ?? this.reels,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    errorMessage: errorMessage,
    favoritePending: favoritePending ?? this.favoritePending,
    toast: toast ?? this.toast,
  );

  @override
  List<Object?> get props => [
    status,
    reels,
    hasMore,
    isLoadingMore,
    errorMessage,
    favoritePending,
    toast,
  ];
}
