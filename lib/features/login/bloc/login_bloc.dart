import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/country_code.dart';
import '../../../data/repositories/auth_repository.dart';

part 'login_event.dart';
part 'login_state.dart';

/// Phone number entry: validates the number for the selected country and
/// requests the OTP (`POST /partners/auth/otp/request`).
class LoginBloc extends Bloc<LoginEvent, LoginState> {
  LoginBloc({required this._repository}) : super(LoginState()) {
    on<LoginMobileChanged>(
      (event, emit) => emit(
        state.copyWith(
          mobile: CountryCode.digitsOf(event.mobile),
          status: LoginStatus.initial,
          showValidation: false,
        ),
      ),
    );
    on<LoginCountryChanged>(
      (event, emit) => emit(
        state.copyWith(
          country: event.country,
          status: LoginStatus.initial,
          showValidation: false,
        ),
      ),
    );
    on<LoginQuickSubmitted>(_onSubmitted);
    on<LoginGoogleSubmitted>(_onGoogle);
  }

  final AuthRepository _repository;

  Future<void> _onSubmitted(
    LoginQuickSubmitted event,
    Emitter<LoginState> emit,
  ) async {
    if (state.status == LoginStatus.submitting) return;
    // Invalid numbers never reach the API.
    if (!state.isValid) {
      emit(state.copyWith(showValidation: true, status: LoginStatus.initial));
      return;
    }
    emit(state.copyWith(status: LoginStatus.submitting));
    try {
      await _repository.requestOtp(state.phone);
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

  /// Google sign-in is not part of this release.
  void _onGoogle(LoginGoogleSubmitted event, Emitter<LoginState> emit) {
    emit(
      state.copyWith(
        status: LoginStatus.failure,
        error: AppStrings.googleUnavailable,
      ),
    );
  }
}
