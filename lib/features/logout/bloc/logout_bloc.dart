import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/repositories/auth_repository.dart';

part 'logout_event.dart';
part 'logout_state.dart';

/// Logs the user out through [AuthRepository] (logout API, then the saved
/// session is cleared). One request at a time: taps while it runs are
/// ignored.
class LogoutBloc extends Bloc<LogoutEvent, LogoutState> {
  LogoutBloc({required AuthRepository authRepository})
    : _authRepository = authRepository,
      super(const LogoutState()) {
    on<LogoutRequested>(_onRequested);
  }

  final AuthRepository _authRepository;

  Future<void> _onRequested(
    LogoutRequested event,
    Emitter<LogoutState> emit,
  ) async {
    if (state.status == LogoutStatus.loading ||
        state.status == LogoutStatus.success) {
      return;
    }
    emit(const LogoutState(status: LogoutStatus.loading));
    try {
      await _authRepository.logout();
      emit(const LogoutState(status: LogoutStatus.success));
    } catch (e) {
      emit(
        LogoutState(
          status: LogoutStatus.failure,
          errorMessage: e is ApiException
              ? e.message
              : AppStrings.logoutFailed,
        ),
      );
    }
  }
}
