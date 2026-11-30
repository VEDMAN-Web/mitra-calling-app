part of 'diamond_bloc.dart';

enum DiamondPacksStatus { loading, success, failure }

enum DiamondBalanceStatus { loading, success, failure }

class DiamondState extends Equatable {
  const DiamondState({
    this.balance = 0,
    this.balanceStatus = DiamondBalanceStatus.loading,
    this.balanceError,
    this.packs = const [],
    this.packsStatus = DiamondPacksStatus.loading,
    this.packsError,
    this.selectedId,
    this.purchasingId,
    this.notice,
  });

  final int balance;
  final DiamondBalanceStatus balanceStatus;
  final String? balanceError;
  final List<DiamondPackageModel> packs;
  final DiamondPacksStatus packsStatus;
  final String? packsError;

  /// Id of the pack the user picked (Continue buys it).
  final String? selectedId;

  /// Id of the package being bought right now (null = none).
  final String? purchasingId;
  final PurchaseNotice? notice;

  bool get isPurchasing => purchasingId != null;

  DiamondPackageModel? get selectedPack =>
      packs.where((p) => p.id == selectedId).firstOrNull;

  DiamondState copyWith({
    int? balance,
    DiamondBalanceStatus? balanceStatus,
    String? balanceError,
    List<DiamondPackageModel>? packs,
    DiamondPacksStatus? packsStatus,
    String? packsError,
    String? selectedId,
    bool clearSelected = false,
    String? purchasingId,
    bool clearPurchasing = false,
    PurchaseNotice? notice,
  }) => DiamondState(
    balance: balance ?? this.balance,
    balanceStatus: balanceStatus ?? this.balanceStatus,
    balanceError: balanceStatus == null ? this.balanceError : balanceError,
    packs: packs ?? this.packs,
    packsStatus: packsStatus ?? this.packsStatus,
    packsError: packsStatus == null ? this.packsError : packsError,
    selectedId: clearSelected ? null : (selectedId ?? this.selectedId),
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
    selectedId,
    purchasingId,
    notice,
  ];
}
