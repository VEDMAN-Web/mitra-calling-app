part of 'wallet_bloc.dart';

enum WalletTab { transactions, withdrawals }

class WalletState extends Equatable {
  const WalletState({
    this.wallet,
    this.account,
    this.transactions = const PagedItems(),
    this.withdrawals = const PagedItems(),
    this.tab = WalletTab.transactions,
    this.isRefreshing = false,
    this.isWithdrawing = false,
    this.error,
    this.notice,
    this.isError = false,
    this.noticeId = 0,
  });

  final WalletSummary? wallet;

  /// Null until saved for the first time.
  final PayoutAccount? account;
  final PagedItems<WalletTransaction> transactions;
  final PagedItems<WithdrawalRequest> withdrawals;
  final WalletTab tab;
  final bool isRefreshing;
  final bool isWithdrawing;

  /// Loading the wallet failed.
  final String? error;

  /// One-off feedback after a withdrawal, keyed by [noticeId].
  final String? notice;
  final bool isError;
  final int noticeId;

  static const Object _keep = Object();

  WalletState copyWith({
    WalletSummary? wallet,
    PayoutAccount? account,
    PagedItems<WalletTransaction>? transactions,
    PagedItems<WithdrawalRequest>? withdrawals,
    WalletTab? tab,
    bool? isRefreshing,
    bool? isWithdrawing,
    Object? error = _keep,
    String? notice,
    bool? isError,
    int? noticeId,
  }) => WalletState(
    wallet: wallet ?? this.wallet,
    account: account ?? this.account,
    transactions: transactions ?? this.transactions,
    withdrawals: withdrawals ?? this.withdrawals,
    tab: tab ?? this.tab,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    isWithdrawing: isWithdrawing ?? this.isWithdrawing,
    error: identical(error, _keep) ? this.error : error as String?,
    notice: notice ?? this.notice,
    isError: isError ?? this.isError,
    noticeId: noticeId ?? this.noticeId,
  );

  @override
  List<Object?> get props => [
    wallet,
    account,
    transactions,
    withdrawals,
    tab,
    isRefreshing,
    isWithdrawing,
    error,
    notice,
    isError,
    noticeId,
  ];
}
