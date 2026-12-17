part of 'wallet_bloc.dart';

sealed class WalletEvent extends Equatable {
  const WalletEvent();

  @override
  List<Object?> get props => [];
}

/// Loads everything; also used for refresh and retry.
class WalletStarted extends WalletEvent {
  const WalletStarted({this.silent = false});
  final bool silent;

  @override
  List<Object?> get props => [silent];
}

class WalletTabSelected extends WalletEvent {
  const WalletTabSelected(this.tab);
  final WalletTab tab;

  @override
  List<Object?> get props => [tab];
}

class WalletMoreRequested extends WalletEvent {
  const WalletMoreRequested();
}

class WalletWithdrawRequested extends WalletEvent {
  const WalletWithdrawRequested(this.amountPaise);
  final int amountPaise;

  @override
  List<Object?> get props => [amountPaise];
}

class _WalletNotificationReceived extends WalletEvent {
  const _WalletNotificationReceived(this.notification);
  final PartnerNotificationEvent notification;

  @override
  List<Object?> get props => [notification];
}

class _WalletRealtimeRefreshRequested extends WalletEvent {
  const _WalletRealtimeRefreshRequested({
    this.includeAccount = false,
    this.includeTransactions = false,
    this.includeWithdrawals = false,
  });

  final bool includeAccount;
  final bool includeTransactions;
  final bool includeWithdrawals;

  @override
  List<Object?> get props => [
    includeAccount,
    includeTransactions,
    includeWithdrawals,
  ];
}
