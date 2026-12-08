import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/coin_package_model.dart';
import '../../../data/models/purchase_notice.dart';
import '../../../data/repositories/wallet_repository.dart';

part 'wallet_event.dart';
part 'wallet_state.dart';

/// App-wide: the balance is shown on Discover and Wallet.
class WalletBloc extends Bloc<WalletEvent, WalletState> {
  WalletBloc({required WalletRepository repository})
    : _repository = repository,
      super(const WalletState()) {
    on<CoinBalanceRequested>(_onBalanceRequested);
    on<CoinPackagesRequested>(_onPackagesRequested);
    on<CoinPackSelected>(_onPackSelected);
    on<WalletReset>((_, emit) {
      _noticeCounter = 0;
      emit(const WalletState());
    });
  }

  final WalletRepository _repository;
  int _noticeCounter = 0;

  /// One purchase at a time: taps while a request runs are ignored. The
  /// server's returned balance is the truth.
  Future<void> _onPackSelected(
    CoinPackSelected event,
    Emitter<WalletState> emit,
  ) async {
    if (state.purchasingId != null) return;
    final pack = event.pack;
    emit(state.copyWith(purchasingId: pack.id));
    try {
      final response = await _repository.purchase(pack.id);
      final coins = response.purchased?.coins ?? pack.coins;
      emit(
        state.copyWith(
          balance: response.coinBalance,
          balanceStatus: BalanceStatus.success,
          clearPurchasing: true,
          notice: PurchaseNotice(
            id: ++_noticeCounter,
            message: AppStrings.coinsAddedToBalance(coins),
            isError: false,
          ),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          clearPurchasing: true,
          notice: PurchaseNotice(
            id: ++_noticeCounter,
            message: e is ApiException
                ? e.message
                : AppStrings.somethingWentWrong,
            isError: true,
          ),
        ),
      );
    }
  }

  Future<void> _onBalanceRequested(
    CoinBalanceRequested event,
    Emitter<WalletState> emit,
  ) async {
    if (!event.silent) {
      emit(state.copyWith(balanceStatus: BalanceStatus.loading));
    }
    try {
      final response = await _repository.getBalance();
      emit(
        state.copyWith(
          balance: response.coinBalance,
          balanceStatus: BalanceStatus.success,
        ),
      );
    } catch (e) {
      if (event.silent) return; // keep showing the last known balance
      emit(
        state.copyWith(
          balanceStatus: BalanceStatus.failure,
          balanceError: e is ApiException
              ? e.message
              : AppStrings.somethingWentWrong,
        ),
      );
    }
  }

  Future<void> _onPackagesRequested(
    CoinPackagesRequested event,
    Emitter<WalletState> emit,
  ) async {
    emit(state.copyWith(packsStatus: PacksStatus.loading));
    try {
      final response = await _repository.getCoinPackages();
      emit(
        state.copyWith(
          packs: response.packages,
          packsStatus: PacksStatus.success,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          packsStatus: PacksStatus.failure,
          packsError: e is ApiException
              ? e.message
              : AppStrings.somethingWentWrong,
        ),
      );
    }
  }
}
