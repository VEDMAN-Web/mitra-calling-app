part of 'payout_account_bloc.dart';

sealed class PayoutAccountEvent extends Equatable {
  const PayoutAccountEvent();

  @override
  List<Object?> get props => [];
}

class PayoutAccountStarted extends PayoutAccountEvent {
  const PayoutAccountStarted({this.silent = false});
  final bool silent;

  @override
  List<Object?> get props => [silent];
}

class PayoutAccountEditToggled extends PayoutAccountEvent {
  const PayoutAccountEditToggled(this.editing);
  final bool editing;

  @override
  List<Object?> get props => [editing];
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

class _PayoutAccountNotificationReceived extends PayoutAccountEvent {
  const _PayoutAccountNotificationReceived(this.notification);
  final PartnerNotificationEvent notification;

  @override
  List<Object?> get props => [notification];
}
