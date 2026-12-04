import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/repositories/auth_repository.dart';

part 'delete_account_event.dart';
part 'delete_account_state.dart';

/// Permanently deletes the account through [AuthRepository] (delete API,
/// then the saved session is cleared). One request at a time: taps while
/// it runs are ignored.
class DeleteAccountBloc extends Bloc<DeleteAccountEvent, DeleteAccountState> {
  DeleteAccountBloc({required AuthRepository authRepository})
    : _authRepository = authRepository,
      super(const DeleteAccountState()) {
    on<DeleteAccountRequested>(_onRequested);
  }

  final AuthRepository _authRepository;

  Future<void> _onRequested(
    DeleteAccountRequested event,
    Emitter<DeleteAccountState> emit,
  ) async {
    if (state.status == DeleteAccountStatus.loading ||
        state.status == DeleteAccountStatus.success) {
      return;
    }
    emit(const DeleteAccountState(status: DeleteAccountStatus.loading));
    try {
      await _authRepository.deleteAccount();
      emit(const DeleteAccountState(status: DeleteAccountStatus.success));
    } catch (e) {
      emit(
        DeleteAccountState(
          status: DeleteAccountStatus.failure,
          errorMessage: e is ApiException
              ? e.message
              : AppStrings.deleteAccountFailed,
        ),
      );
    }
  }
}
