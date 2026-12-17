import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/paginated_list.dart';
import '../../../data/models/wallet_models.dart';
import '../../../data/repositories/wallet_repository.dart';

part 'wallet_event.dart';
part 'wallet_state.dart';

class WalletBloc extends Bloc<WalletEvent, WalletState> {
  WalletBloc({required this._repository}) : super(const WalletState()) {
    on<WalletStarted>(_onStarted);
    on<WalletTabSelected>((e, emit) => emit(state.copyWith(tab: e.tab)));
    on<WalletMoreRequested>(_onMore);
    on<WalletWithdrawRequested>(_onWithdraw);
    on<_WalletNotificationReceived>(_onNotification);
    on<_WalletRealtimeRefreshRequested>(_onPartialRefresh);

    _subscriptions = [
      _repository.notifications.listen(
        (n) => add(_WalletNotificationReceived(n)),
      ),
      _repository.giftReceivedEvents.listen(
        (_) => add(
          const _WalletRealtimeRefreshRequested(includeTransactions: true),
        ),
      ),
      _repository.callEarningEvents.listen(
        (_) => add(
          const _WalletRealtimeRefreshRequested(includeTransactions: true),
        ),
      ),
      _repository.walletChanged.listen(
        (_) => add(
          const _WalletRealtimeRefreshRequested(
            includeAccount: true,
            includeTransactions: true,
            includeWithdrawals: true,
          ),
        ),
      ),
    ];
  }

  final WalletRepository _repository;
  late final List<StreamSubscription<Object?>> _subscriptions;

  /// Loads balance, payout details and the first page of both lists.
  Future<void> _onStarted(
    WalletStarted event,
    Emitter<WalletState> emit,
  ) async {
    if (!event.silent && state.isRefreshing) return;
    if (!event.silent) {
      emit(state.copyWith(isRefreshing: true, error: null));
    }
    try {
      final wallet = _repository.fetchWallet();
      final account = _repository.fetchPayoutAccount();
      final transactions = _repository.fetchTransactions(
        limit: ApiConfig.pageSize,
      );
      final withdrawals = _repository.fetchWithdrawals(
        limit: ApiConfig.pageSize,
      );
      await Future.wait([wallet, account, transactions, withdrawals]);
      emit(
        WalletState(
          wallet: await wallet,
          account: await account,
          transactions: state.transactions.withPage(
            await transactions,
            reset: true,
          ),
          withdrawals: state.withdrawals.withPage(
            await withdrawals,
            reset: true,
          ),
          tab: state.tab,
          isWithdrawing: state.isWithdrawing,
          noticeId: state.noticeId,
          notice: state.notice,
          isError: state.isError,
        ),
      );
    } catch (e) {
      final msg = ApiException.messageOf(e);
      emit(
        state.copyWith(
          isRefreshing: false,
          error: state.wallet == null ? msg : null,
          notice: !event.silent && state.wallet != null ? msg : null,
          isError: !event.silent && state.wallet != null ? true : null,
          noticeId: !event.silent && state.wallet != null
              ? state.noticeId + 1
              : null,
        ),
      );
    }
  }

  Future<void> _onNotification(
    _WalletNotificationReceived event,
    Emitter<WalletState> emit,
  ) async {
    final n = event.notification;
    if (n.isPayoutAccountEvent) {
      await _onPartialRefresh(
        const _WalletRealtimeRefreshRequested(includeAccount: true),
        emit,
      );
    } else if (n.isWithdrawalEvent) {
      await _onPartialRefresh(
        const _WalletRealtimeRefreshRequested(
          includeTransactions: true,
          includeWithdrawals: true,
        ),
        emit,
      );
    }
  }

  Future<void> _onPartialRefresh(
    _WalletRealtimeRefreshRequested event,
    Emitter<WalletState> emit,
  ) async {
    if (state.wallet == null) return;
    try {
      final walletFuture = _repository.fetchWallet();
      final accountFuture = event.includeAccount
          ? _repository.fetchPayoutAccount()
          : null;
      final txFuture = event.includeTransactions
          ? _repository.fetchTransactions(limit: ApiConfig.pageSize)
          : null;
      final wdFuture = event.includeWithdrawals
          ? _repository.fetchWithdrawals(limit: ApiConfig.pageSize)
          : null;
      await Future.wait([
        walletFuture,
        ?accountFuture,
        ?txFuture,
        ?wdFuture,
      ]);
      emit(
        state.copyWith(
          wallet: await walletFuture,
          account: accountFuture != null ? await accountFuture : state.account,
          transactions: txFuture != null
              ? state.transactions.withPage(await txFuture, reset: true)
              : null,
          withdrawals: wdFuture != null
              ? state.withdrawals.withPage(await wdFuture, reset: true)
              : null,
        ),
      );
    } catch (_) {
      // Keep current data if background refresh fails.
    }
  }

  Future<void> _onMore(
    WalletMoreRequested event,
    Emitter<WalletState> emit,
  ) async {
    if (state.isRefreshing) return;
    if (state.tab == WalletTab.transactions) {
      if (!state.transactions.canLoadMore) return;
      emit(state.copyWith(transactions: state.transactions.loadingMore(true)));
      try {
        final page = await _repository.fetchTransactions(
          page: state.transactions.nextPage,
          limit: ApiConfig.pageSize,
        );
        emit(state.copyWith(transactions: state.transactions.withPage(page)));
      } catch (_) {
        emit(
          state.copyWith(transactions: state.transactions.loadingMore(false)),
        );
      }
    } else {
      if (!state.withdrawals.canLoadMore) return;
      emit(state.copyWith(withdrawals: state.withdrawals.loadingMore(true)));
      try {
        final page = await _repository.fetchWithdrawals(
          page: state.withdrawals.nextPage,
          limit: ApiConfig.pageSize,
        );
        emit(state.copyWith(withdrawals: state.withdrawals.withPage(page)));
      } catch (_) {
        emit(state.copyWith(withdrawals: state.withdrawals.loadingMore(false)));
      }
    }
  }

  Future<void> _onWithdraw(
    WalletWithdrawRequested event,
    Emitter<WalletState> emit,
  ) async {
    if (state.isWithdrawing) return;

    // Client-side pre-checks before POST /partners/withdrawals.
    if (state.account == null || state.account!.isRejected) {
      emit(
        state.copyWith(
          notice: AppStrings.payoutNotApprovedError,
          isError: true,
          noticeId: state.noticeId + 1,
        ),
      );
      return;
    }
    if (state.hasActiveWithdrawal) {
      emit(
        state.copyWith(
          notice: AppStrings.activeWithdrawalError,
          isError: true,
          noticeId: state.noticeId + 1,
        ),
      );
      return;
    }
    final available = state.wallet?.availablePaise ?? 0;
    if (available < kMinWithdrawalPaise || event.amountPaise < kMinWithdrawalPaise) {
      emit(
        state.copyWith(
          notice: AppStrings.minWithdrawalError,
          isError: true,
          noticeId: state.noticeId + 1,
        ),
      );
      return;
    }
    if (event.amountPaise > available) {
      emit(
        state.copyWith(
          notice: AppStrings.exceedsBalanceError,
          isError: true,
          noticeId: state.noticeId + 1,
        ),
      );
      return;
    }

    emit(state.copyWith(isWithdrawing: true));
    try {
      final request = await _repository.requestWithdrawal(event.amountPaise);
      final walletFuture = _repository.fetchWallet().catchError(
        (_) => state.wallet!,
      );
      final txFuture = _repository
          .fetchTransactions(limit: ApiConfig.pageSize)
          .then<PaginatedList<WalletTransaction>?>((v) => v)
          .catchError((_) => null);
      final wdFuture = _repository
          .fetchWithdrawals(limit: ApiConfig.pageSize)
          .then<PaginatedList<WithdrawalRequest>?>((v) => v)
          .catchError((_) => null);
      await Future.wait([walletFuture, txFuture, wdFuture]);

      final txPage = await txFuture;
      final wdPage = await wdFuture;
      final nextWithdrawals = wdPage != null
          ? state.withdrawals.withPage(wdPage, reset: true)
          : PagedItems<WithdrawalRequest>(
              items: [request, ...state.withdrawals.items],
              page: state.withdrawals.page,
              total: state.withdrawals.total == null
                  ? null
                  : state.withdrawals.total! + 1,
              hasMore: state.withdrawals.hasMore,
            );
      if (wdPage != null &&
          !nextWithdrawals.items.any((w) => w.id == request.id)) {
        nextWithdrawals.items.insert(0, request);
      }

      emit(
        state.copyWith(
          isWithdrawing: false,
          wallet: await walletFuture,
          transactions: txPage != null
              ? state.transactions.withPage(txPage, reset: true)
              : null,
          withdrawals: nextWithdrawals,
          tab: WalletTab.withdrawals,
          notice: _withdrawalSuccessMessage(request.status),
          isError: false,
          noticeId: state.noticeId + 1,
        ),
      );
    } catch (e) {
      if (e is ApiException &&
          (e.type == ApiErrorType.conflict || e.statusCode == 409)) {
        await _onPartialRefresh(
          const _WalletRealtimeRefreshRequested(includeWithdrawals: true),
          emit,
        );
      }
      emit(
        state.copyWith(
          isWithdrawing: false,
          notice: ApiException.messageOf(e),
          isError: true,
          noticeId: state.noticeId + 1,
        ),
      );
    }
  }

  static String _withdrawalSuccessMessage(String status) => switch (status) {
    'paid' || 'completed' => AppStrings.withdrawalPaidSuccess,
    'processing' => AppStrings.withdrawalProcessing,
    _ => AppStrings.withdrawalRequested,
  };

  @override
  Future<void> close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    return super.close();
  }
}
