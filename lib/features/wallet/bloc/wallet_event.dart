part of 'wallet_bloc.dart';

sealed class WalletEvent extends Equatable {
  const WalletEvent();

  @override
  List<Object?> get props => [];
}

/// Fetch the coin balance. [silent] keeps the current number on screen
/// (no shimmer, no error) - used to re-sync after a purchase.
class CoinBalanceRequested extends WalletEvent {
  const CoinBalanceRequested({this.silent = false});

  final bool silent;

  @override
  List<Object?> get props => [silent];
}

/// Fetch the coin packs from the API (first open of the screen, or Retry).
/// Logged out: forget the previous user's balance and packs.
class WalletReset extends WalletEvent {
  const WalletReset();
}

class CoinPackagesRequested extends WalletEvent {
  const CoinPackagesRequested();
}

class CoinPackSelected extends WalletEvent {
  const CoinPackSelected(this.pack);

  final CoinPackageModel pack;

  @override
  List<Object?> get props => [pack];
}
