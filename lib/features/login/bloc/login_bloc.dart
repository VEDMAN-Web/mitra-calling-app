import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/repositories/auth_repository.dart';

part 'login_event.dart';
part 'login_state.dart';

/// Email entry: validates the address and requests the OTP
/// (`POST /partners/auth/email/otp/request`).
class LoginBloc extends Bloc<LoginEvent, LoginState> {
  LoginBloc({required this._repository}) : super(const LoginState()) {
    on<LoginEmailChanged>(
      (event, emit) => emit(
        state.copyWith(
          email: event.email,
          status: LoginStatus.initial,
          showValidation: false,
        ),
      ),
    );
    on<LoginSubmitted>(_onSubmitted);
  }

  final AuthRepository _repository;

  Future<void> _onSubmitted(
    LoginSubmitted event,
    Emitter<LoginState> emit,
  ) async {
    if (state.status == LoginStatus.submitting) return;
    // Invalid addresses never reach the API.
    if (!state.isValid) {
      emit(state.copyWith(showValidation: true, status: LoginStatus.initial));
      return;
    }
    emit(state.copyWith(status: LoginStatus.submitting));
    try {
      await _repository.requestEmailOtp(state.email.trim());
      emit(state.copyWith(status: LoginStatus.success));
    } catch (e) {
      emit(
        state.copyWith(
          status: LoginStatus.failure,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }
}
