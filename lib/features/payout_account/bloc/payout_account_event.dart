part of 'payout_account_bloc.dart';

sealed class PayoutAccountEvent extends Equatable {
  const PayoutAccountEvent();

  @override
  List<Object?> get props => [];
}

class PayoutAccountChanged extends PayoutAccountEvent {
  const PayoutAccountChanged(this.input);
  final PayoutAccountInput input;

  @override
  List<Object?> get props => [input];
}

class PayoutAccountSubmitted extends PayoutAccountEvent {
  const PayoutAccountSubmitted();
}
