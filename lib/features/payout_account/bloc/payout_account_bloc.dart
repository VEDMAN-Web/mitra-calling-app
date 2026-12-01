import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/wallet_models.dart';
import '../../../data/repositories/wallet_repository.dart';

part 'payout_account_event.dart';
part 'payout_account_state.dart';

class PayoutAccountBloc extends Bloc<PayoutAccountEvent, PayoutAccountState> {
  PayoutAccountBloc({required this._repository, PayoutAccount? current})
    : super(
        PayoutAccountState(
          // Masked numbers can't be edited, so only safe fields carry over.
          input: PayoutAccountInput(
            method: current?.method ?? PayoutMethod.upi,
            accountHolder: current?.accountHolder ?? '',
            ifsc: current?.ifsc ?? '',
          ),
        ),
      ) {
    on<PayoutAccountChanged>(
      (e, emit) => emit(
        PayoutAccountState(input: e.input, status: PayoutAccountStatus.editing),
      ),
    );
    on<PayoutAccountSubmitted>(_onSubmitted);
  }

  final WalletRepository _repository;

  Future<void> _onSubmitted(
    PayoutAccountSubmitted event,
    Emitter<PayoutAccountState> emit,
  ) async {
    if (!state.input.isValid || state.status == PayoutAccountStatus.saving) {
      return;
    }
    emit(
      PayoutAccountState(
        input: state.input,
        status: PayoutAccountStatus.saving,
      ),
    );
    try {
      await _repository.savePayoutAccount(state.input);
      emit(
        PayoutAccountState(
          input: state.input,
          status: PayoutAccountStatus.saved,
        ),
      );
    } catch (e) {
      emit(
        PayoutAccountState(
          input: state.input,
          status: PayoutAccountStatus.failure,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }
}
