import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/payments/google_play_payments.dart';
import '../../../core/payments/payment_checkout.dart';
import '../../../data/models/diamond_package_model.dart';
import '../../../data/models/diamond_purchase_response.dart';
import '../../../data/models/purchase_notice.dart';
import '../../../data/repositories/diamond_repository.dart';

part 'diamond_event.dart';
part 'diamond_state.dart';

/// Diamond balance, packs and purchase for the Coins (wallet) screen.
class DiamondBloc extends Bloc<DiamondEvent, DiamondState> {
  DiamondBloc({
    required DiamondRepository repository,
    PaymentCheckout? checkout,
    this._play,
  }) : _repository = repository,
       _checkout = checkout ?? RazorpayPaymentCheckout(),
       super(_initialState(repository)) {
    on<DiamondBalanceRequested>(_onBalanceRequested);
    on<DiamondPackagesRequested>(_onPackagesRequested);
    on<DiamondPackSelected>(_onPackSelected);
    on<DiamondPurchaseRequested>(_onPurchaseRequested);
    on<DiamondBalanceUpdated>(_onBalanceUpdated);
    on<_DiamondBalanceSynced>(_onBalanceSynced);
    _balanceSub = _repository.balanceUpdates.listen((balance) {
      if (!isClosed) add(_DiamondBalanceSynced(balance));
    });
  }

  static DiamondState _initialState(DiamondRepository repository) {
    final cached = repository.latestBalance;
    if (cached == null) return const DiamondState();
    return DiamondState(
      balance: cached,
      balanceStatus: DiamondBalanceStatus.success,
    );
  }

  final DiamondRepository _repository;
  final PaymentCheckout _checkout;
  final PlayPayments? _play;

  /// Set by the server with the packs: purchases start on Google's screen.
  bool _googlePlayOn = false;
  late final StreamSubscription<int> _balanceSub;
  int _noticeCounter = 0;

  static String _messageOf(Object e) =>
      e is ApiException ? e.message : AppStrings.somethingWentWrong;

  Future<void> _onBalanceRequested(
    DiamondBalanceRequested event,
    Emitter<DiamondState> emit,
  ) async {
    _finishOldPlayPurchases();
    if (!event.silent) {
      emit(state.copyWith(balanceStatus: DiamondBalanceStatus.loading));
    }
    try {
      final response = await _repository.getBalance();
      final latest = _repository.latestBalance ?? response.diamondBalance;
      emit(
        state.copyWith(
          balance: latest,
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
      final response = await _repository.getPackages();
      final packs = response.packages;
      _googlePlayOn = response.googlePlayBilling;
      _finishOldPlayPurchases();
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
    if (_repository.latestBalance == event.balance &&
        state.balance == event.balance &&
        state.balanceStatus == DiamondBalanceStatus.success) {
      return;
    }
    _repository.publishBalance(event.balance);
    emit(
      state.copyWith(
        balance: event.balance,
        balanceStatus: DiamondBalanceStatus.success,
      ),
    );
  }

  void _onBalanceSynced(
    _DiamondBalanceSynced event,
    Emitter<DiamondState> emit,
  ) {
    if (state.balance == event.balance &&
        state.balanceStatus == DiamondBalanceStatus.success) {
      return;
    }
    emit(
      state.copyWith(
        balance: event.balance,
        balanceStatus: DiamondBalanceStatus.success,
      ),
    );
  }

  /// Adds diamonds that were paid with Google Play but never confirmed. The
  /// new balance arrives through [DiamondRepository.balanceUpdates].
  void _finishOldPlayPurchases() {
    if (_googlePlayOn) _play?.finishOldPurchases().ignore();
  }

  /// Buys the selected pack with Razorpay: the server creates the order,
  /// Razorpay Checkout takes the payment, the server verifies it and adds
  /// the diamonds. One purchase at a time; the server's returned balance is
  /// the truth (fetched again if the response has none).
  ///
  /// When the server has switched Google Play on, Google's screen comes first
  /// and the user picks Google Play or Razorpay there.
  static int _activePurchases = 0;

  /// True while any [DiamondBloc] instance (including the Buy Diamonds sheet's
  /// local bloc) is in the middle of a purchase flow.
  static final ValueNotifier<bool> isAnyPurchasing = ValueNotifier(false);

  Future<void> _onPurchaseRequested(
    DiamondPurchaseRequested event,
    Emitter<DiamondState> emit,
  ) async {
    final pack = state.selectedPack;
    if (state.isPurchasing || pack == null) return;
    _activePurchases++;
    isAnyPurchasing.value = true;
    emit(state.copyWith(purchasingId: pack.id));
    try {
      String? playToken;
      if (_googlePlayOn && _play != null) {
        final result = await _play.buy(pack.productId);
        switch (result) {
          case PlayPaid(:final response):
            await _onPaid(response, pack, emit);
            return;
          case PlayCancelled():
            _endPurchase('Payment cancelled', emit);
            return;
          case PlayFailed(:final message):
            _endPurchase(message, emit);
            return;
          case PlayPending():
            _endPurchase(AppStrings.paymentPending, emit, isPending: true);
            return;
          case PlayChoseRazorpay(:final token):
            playToken = token;
          case PlayUnavailable():
            break; // nothing was paid: Razorpay, as without Google Play
        }
      }
      final order = await _repository.createRazorpayOrder(
        pack.id,
        playToken: playToken,
      );
      final result = await _checkout.open(
        order,
        description:
            '${DiamondPackageModel.groupThousands('${pack.diamonds}')} diamonds',
      );
      if (result is CheckoutCancelled) {
        emit(
          state.copyWith(
            clearPurchasing: true,
            notice: PurchaseNotice(
              id: ++_noticeCounter,
              message: 'Payment cancelled',
              isError: true,
            ),
          ),
        );
        return;
      }
      if (result is CheckoutFailed) {
        emit(
          state.copyWith(
            clearPurchasing: true,
            notice: PurchaseNotice(
              id: ++_noticeCounter,
              message: result.message,
              isError: true,
            ),
          ),
        );
        return;
      }
      final paid = result as CheckoutSuccess;
      final response = await _repository.verifyRazorpayPayment(
        orderId: paid.orderId,
        paymentId: paid.paymentId,
        signature: paid.signature,
      );
      await _onPaid(response, pack, emit);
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
    } finally {
      if (_activePurchases > 0) _activePurchases--;
      isAnyPurchasing.value = _activePurchases > 0;
    }
  }

  /// The server confirmed the payment: show the new balance.
  Future<void> _onPaid(
    DiamondPurchaseResponse response,
    DiamondPackageModel pack,
    Emitter<DiamondState> emit,
  ) async {
    var balance = response.diamondBalance;
    if (balance == null) {
      try {
        balance = (await _repository.getBalance()).diamondBalance;
      } catch (_) {
        balance = state.balance + (response.diamondsAdded ?? pack.diamonds);
      }
    }
    _repository.publishBalance(balance);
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
  }

  /// A Google Play purchase that ended without diamonds (yet).
  void _endPurchase(
    String message,
    Emitter<DiamondState> emit, {
    bool isPending = false,
  }) {
    emit(
      state.copyWith(
        clearPurchasing: true,
        notice: PurchaseNotice(
          id: ++_noticeCounter,
          message: message,
          isError: !isPending,
          isPending: isPending,
        ),
      ),
    );
  }

  @override
  Future<void> close() async {
    await _balanceSub.cancel();
    return super.close();
  }
}
