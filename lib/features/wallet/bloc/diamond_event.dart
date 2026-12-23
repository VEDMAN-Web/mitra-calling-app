part of 'diamond_bloc.dart';

sealed class DiamondEvent extends Equatable {
  const DiamondEvent();

  @override
  List<Object?> get props => [];
}

/// Fetch the diamond balance. [silent] keeps the current number on screen
/// (no shimmer, no error).
class DiamondBalanceRequested extends DiamondEvent {
  const DiamondBalanceRequested({this.silent = false});

  final bool silent;

  @override
  List<Object?> get props => [silent];
}

/// Fetch the diamond packs (first open of the screen, or Retry).
class DiamondPackagesRequested extends DiamondEvent {
  const DiamondPackagesRequested();
}

/// The user tapped a pack card.
class DiamondPackSelected extends DiamondEvent {
  const DiamondPackSelected(this.packageId);

  final String packageId;

  @override
  List<Object?> get props => [packageId];
}

/// Continue: buy the selected pack.
class DiamondPurchaseRequested extends DiamondEvent {
  const DiamondPurchaseRequested();
}

/// A live balance pushed by the server during a real call
/// (`call:diamonds_deducted`): replaces the shown balance at once, no
/// request.
class DiamondBalanceUpdated extends DiamondEvent {
  const DiamondBalanceUpdated(this.balance);

  final int balance;

  @override
  List<Object?> get props => [balance];
}

/// Internal event emitted when [DiamondRepository.balanceUpdates] broadcasts
/// a confirmed balance change from another screen, dialog, or socket event.
class _DiamondBalanceSynced extends DiamondEvent {
  const _DiamondBalanceSynced(this.balance);

  final int balance;

  @override
  List<Object?> get props => [balance];
}
