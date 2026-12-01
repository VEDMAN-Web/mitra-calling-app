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
  }

  final WalletRepository _repository;

  /// Loads balance, payout details and the first page of both lists.
  Future<void> _onStarted(
    WalletStarted event,
    Emitter<WalletState> emit,
  ) async {
    if (state.isRefreshing) return;
    emit(state.copyWith(isRefreshing: true, error: null));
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
          noticeId: state.noticeId,
          notice: state.notice,
          isError: state.isError,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(isRefreshing: false, error: ApiException.messageOf(e)),
      );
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
    emit(state.copyWith(isWithdrawing: true));
    try {
      final request = await _repository.requestWithdrawal(event.amountPaise);
      final wallet = await _repository.fetchWallet().catchError(
        (_) => state.wallet!,
      );
      emit(
        state.copyWith(
          isWithdrawing: false,
          wallet: wallet,
          tab: WalletTab.withdrawals,
          withdrawals: PagedItems(
            items: [request, ...state.withdrawals.items],
            page: state.withdrawals.page,
            total: state.withdrawals.total == null
                ? null
                : state.withdrawals.total! + 1,
            hasMore: state.withdrawals.hasMore,
          ),
          notice: AppStrings.withdrawalRequested,
          isError: false,
          noticeId: state.noticeId + 1,
        ),
      );
    } catch (e) {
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
}
