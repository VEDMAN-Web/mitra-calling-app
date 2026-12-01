part of 'gift_rewards_bloc.dart';

class GiftRewardsState extends Equatable {
  const GiftRewardsState({this.summary, this.gifts = const []});

  final DailySummary? summary;
  final List<GiftRecord> gifts;

  bool get isLoading => summary == null;

  @override
  List<Object?> get props => [summary, gifts];
}
