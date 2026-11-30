part of 'wallet_bloc.dart';

enum PacksStatus { loading, success, failure }

enum BalanceStatus { loading, success, failure }

class WalletState extends Equatable {
  const WalletState({
    this.balance = 0,
    this.balanceStatus = BalanceStatus.loading,
    this.balanceError,
    this.packs = const [],
    this.packsStatus = PacksStatus.loading,
    this.packsError,
    this.purchasingId,
    this.notice,
  });

  final int balance;
  final BalanceStatus balanceStatus;
  final String? balanceError;
  final List<CoinPackageModel> packs;
  final PacksStatus packsStatus;
  final String? packsError;

  /// Id of the package being bought right now (null = none).
  final String? purchasingId;
  final PurchaseNotice? notice;

  WalletState copyWith({
    int? balance,
    BalanceStatus? balanceStatus,
    String? balanceError,
    List<CoinPackageModel>? packs,
    PacksStatus? packsStatus,
    String? packsError,
    String? purchasingId,
    bool clearPurchasing = false,
    PurchaseNotice? notice,
  }) => WalletState(
    balance: balance ?? this.balance,
    balanceStatus: balanceStatus ?? this.balanceStatus,
    balanceError: balanceStatus == null ? this.balanceError : balanceError,
    packs: packs ?? this.packs,
    packsStatus: packsStatus ?? this.packsStatus,
    packsError: packsStatus == null ? this.packsError : packsError,
    purchasingId: clearPurchasing ? null : (purchasingId ?? this.purchasingId),
    notice: notice ?? this.notice,
  );

  @override
  List<Object?> get props => [
    balance,
    balanceStatus,
    balanceError,
    packs,
    packsStatus,
    packsError,
    purchasingId,
    notice,
  ];
}
