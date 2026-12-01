part of 'gift_rewards_bloc.dart';

sealed class GiftRewardsEvent extends Equatable {
  const GiftRewardsEvent();

  @override
  List<Object?> get props => [];
}

class GiftRewardsStarted extends GiftRewardsEvent {
  const GiftRewardsStarted();
}

class GiftRewardsMoreRequested extends GiftRewardsEvent {
  const GiftRewardsMoreRequested();
}
