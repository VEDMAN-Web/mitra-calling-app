import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/wallet_models.dart';
import '../../../data/repositories/wallet_repository.dart';

part 'payout_account_event.dart';
part 'payout_account_state.dart';

class PayoutAccountBloc extends Bloc<PayoutAccountEvent, PayoutAccountState> {
  PayoutAccountBloc({required this._repository, PayoutAccount? current})
    : super(
        PayoutAccountState(
          account: current,
          isEditingForm: current == null || current.isRejected,
          // Masked numbers can't be edited, so only safe fields carry over.
          input: _inputFrom(current),
        ),
      ) {
    on<PayoutAccountStarted>(_onStarted);
    on<PayoutAccountEditToggled>(
      (e, emit) => emit(
        state.copyWith(
          isEditingForm: e.editing,
          status: PayoutAccountStatus.editing,
          error: null,
        ),
      ),
    );
    on<PayoutAccountChanged>(
      (e, emit) => emit(
        state.copyWith(
          input: e.input,
          status: PayoutAccountStatus.editing,
          error: null,
        ),
      ),
    );
    on<PayoutAccountSubmitted>(_onSubmitted);
    on<_PayoutAccountNotificationReceived>(_onNotification);

    _notificationSub = _repository.notifications
        .where((n) => n.isPayoutAccountEvent)
        .listen((n) => add(_PayoutAccountNotificationReceived(n)));
  }

  final WalletRepository _repository;
  late final StreamSubscription<PartnerNotificationEvent> _notificationSub;

  static PayoutAccountInput _inputFrom(PayoutAccount? account) =>
      PayoutAccountInput(
        method: account?.method ?? PayoutMethod.upi,
        accountHolder: account?.accountHolder ?? '',
        ifsc: account?.ifsc ?? '',
      );

  Future<void> _onStarted(
    PayoutAccountStarted event,
    Emitter<PayoutAccountState> emit,
  ) async {
    if (!event.silent) {
      emit(state.copyWith(isLoading: true, loadError: null));
    }
    try {
      final hadAccount = state.account != null;
      final account = await _repository.fetchPayoutAccount();
      final shouldOpenForm =
          account == null ||
          account.isRejected ||
          (hadAccount && state.isEditingForm);
      emit(
        state.copyWith(
          account: account,
          isLoading: false,
          loadError: null,
          isEditingForm: shouldOpenForm,
          input: hadAccount && state.isEditingForm && state.account == account
              ? state.input
              : _inputFrom(account),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          isLoading: false,
          loadError: state.account == null ? ApiException.messageOf(e) : null,
        ),
      );
    }
  }

  Future<void> _onNotification(
    _PayoutAccountNotificationReceived event,
    Emitter<PayoutAccountState> emit,
  ) async {
    await _onStarted(const PayoutAccountStarted(silent: true), emit);
    final n = event.notification;
    if (n.type == PartnerNotificationEvent.payoutAccountRejected) {
      final reason = n.reason ?? state.account?.rejectReason;
      final msg = reason != null && reason.isNotEmpty
          ? '${AppStrings.payoutRejectedNotice}: $reason'
          : AppStrings.payoutRejectedNotice;
      emit(
        state.copyWith(
          notice: msg,
          noticeIsError: true,
          noticeId: state.noticeId + 1,
        ),
      );
    }
  }

  Future<void> _onSubmitted(
    PayoutAccountSubmitted event,
    Emitter<PayoutAccountState> emit,
  ) async {
    if (!state.input.isValid || state.status == PayoutAccountStatus.saving) {
      return;
    }
    emit(state.copyWith(status: PayoutAccountStatus.saving, error: null));
    try {
      final saved = await _repository.savePayoutAccount(state.input);
      emit(
        state.copyWith(
          account: saved,
          isEditingForm: false,
          didSave: true,
          status: PayoutAccountStatus.saved,
          notice: AppStrings.payoutSaved,
          noticeIsError: false,
          noticeId: state.noticeId + 1,
        ),
      );
    } catch (e) {
      final message = ApiException.messageOf(e);
      emit(
        state.copyWith(
          status: PayoutAccountStatus.failure,
          error: message,
          notice: message,
          noticeIsError: true,
          noticeId: state.noticeId + 1,
        ),
      );
    }
  }

  @override
  Future<void> close() async {
    await _notificationSub.cancel();
    return super.close();
  }
}
