part of 'wallet_bloc.dart';

sealed class WalletEvent extends Equatable {
  const WalletEvent();

  @override
  List<Object?> get props => [];
}

/// Loads everything; also used for refresh and retry.
class WalletStarted extends WalletEvent {
  const WalletStarted();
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
