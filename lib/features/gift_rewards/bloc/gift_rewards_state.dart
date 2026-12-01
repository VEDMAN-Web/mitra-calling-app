part of 'gift_rewards_bloc.dart';

class GiftRewardsState extends Equatable {
  const GiftRewardsState({
    this.summary,
    this.gifts = const PagedItems(),
    this.isRefreshing = false,
    this.error,
  });

  final GiftSummary? summary;
  final PagedItems<GiftRecord> gifts;
  final bool isRefreshing;
  final String? error;

  bool get isLoading => summary == null && error == null;

  static const Object _keep = Object();

  GiftRewardsState copyWith({
    GiftSummary? summary,
    PagedItems<GiftRecord>? gifts,
    bool? isRefreshing,
    Object? error = _keep,
  }) => GiftRewardsState(
    summary: summary ?? this.summary,
    gifts: gifts ?? this.gifts,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    error: identical(error, _keep) ? this.error : error as String?,
  );

  @override
  List<Object?> get props => [summary, gifts, isRefreshing, error];
}
