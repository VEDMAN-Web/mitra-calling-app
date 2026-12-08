import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/diamond_package_model.dart';
import '../../../data/models/purchase_notice.dart';
import '../../../data/repositories/diamond_repository.dart';

part 'diamond_event.dart';
part 'diamond_state.dart';

/// Diamond balance, packs and purchase for the Coins (wallet) screen.
class DiamondBloc extends Bloc<DiamondEvent, DiamondState> {
  DiamondBloc({required DiamondRepository repository})
    : _repository = repository,
      super(const DiamondState()) {
    on<DiamondBalanceRequested>(_onBalanceRequested);
    on<DiamondPackagesRequested>(_onPackagesRequested);
    on<DiamondPackSelected>(_onPackSelected);
    on<DiamondPurchaseRequested>(_onPurchaseRequested);
    on<DiamondBalanceUpdated>(_onBalanceUpdated);
  }

  final DiamondRepository _repository;
  int _noticeCounter = 0;

  static String _messageOf(Object e) =>
      e is ApiException ? e.message : AppStrings.somethingWentWrong;

  Future<void> _onBalanceRequested(
    DiamondBalanceRequested event,
    Emitter<DiamondState> emit,
  ) async {
    if (!event.silent) {
      emit(state.copyWith(balanceStatus: DiamondBalanceStatus.loading));
    }
    try {
      final response = await _repository.getBalance();
      emit(
        state.copyWith(
          balance: response.diamondBalance,
          balanceStatus: DiamondBalanceStatus.success,
        ),
      );
    } catch (e) {
      if (event.silent) return; // keep showing the last known balance
      emit(
        state.copyWith(
          balanceStatus: DiamondBalanceStatus.failure,
          balanceError: _messageOf(e),
        ),
      );
    }
  }

  Future<void> _onPackagesRequested(
    DiamondPackagesRequested event,
    Emitter<DiamondState> emit,
  ) async {
    emit(state.copyWith(packsStatus: DiamondPacksStatus.loading));
    try {
      final packs = (await _repository.getPackages()).packages;
      // Keep the user's choice if it is still offered; otherwise preselect
      // the best-value pack (or the first one).
      final keep = packs.any((p) => p.id == state.selectedId);
      final preferred = packs.where((p) => p.bestValue).firstOrNull;
      emit(
        state.copyWith(
          packs: packs,
          packsStatus: DiamondPacksStatus.success,
          selectedId: keep
              ? state.selectedId
              : (preferred ?? packs.firstOrNull)?.id,
          clearSelected: !keep && packs.isEmpty,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          packsStatus: DiamondPacksStatus.failure,
          packsError: _messageOf(e),
        ),
      );
    }
  }

  void _onPackSelected(DiamondPackSelected event, Emitter<DiamondState> emit) {
    if (state.isPurchasing) return;
    emit(state.copyWith(selectedId: event.packageId));
  }

  void _onBalanceUpdated(
    DiamondBalanceUpdated event,
    Emitter<DiamondState> emit,
  ) {
    emit(
      state.copyWith(
        balance: event.balance,
        balanceStatus: DiamondBalanceStatus.success,
      ),
    );
  }

  /// Buys the selected pack. One purchase at a time; the server's returned
  /// balance is the truth (fetched again if the response has none).
  Future<void> _onPurchaseRequested(
    DiamondPurchaseRequested event,
    Emitter<DiamondState> emit,
  ) async {
    final pack = state.selectedPack;
    if (state.isPurchasing || pack == null) return;
    emit(state.copyWith(purchasingId: pack.id));
    try {
      final response = await _repository.purchase(pack.id);
      var balance = response.diamondBalance;
      if (balance == null) {
        try {
          balance = (await _repository.getBalance()).diamondBalance;
        } catch (_) {
          balance = state.balance + (response.diamondsAdded ?? pack.diamonds);
        }
      }
      final added = response.diamondsAdded ?? pack.diamonds;
      emit(
        state.copyWith(
          balance: balance,
          balanceStatus: DiamondBalanceStatus.success,
          clearPurchasing: true,
          notice: PurchaseNotice(
            id: ++_noticeCounter,
            message:
                response.message ??
                'Added ${DiamondPackageModel.groupThousands('$added')} '
                    'diamonds to your balance',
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
            message: _messageOf(e),
            isError: true,
          ),
        ),
      );
    }
  }
}
