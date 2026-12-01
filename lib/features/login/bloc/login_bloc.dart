import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../data/repositories/partner_repository.dart';

part 'login_event.dart';
part 'login_state.dart';

class LoginBloc extends Bloc<LoginEvent, LoginState> {
  LoginBloc({required PartnerRepository repository})
    : _repository = repository,
      super(const LoginState()) {
    on<LoginMobileChanged>(
      (event, emit) => emit(
        state.copyWith(mobile: event.mobile, status: LoginStatus.initial),
      ),
    );
    on<LoginQuickSubmitted>(_onQuick);
    on<LoginGoogleSubmitted>(_onGoogle);
  }

  final PartnerRepository _repository;

  static final RegExp _mobilePattern = RegExp(r'^[6-9]\d{9}$');

  Future<void> _onQuick(
    LoginQuickSubmitted event,
    Emitter<LoginState> emit,
  ) async {
    if (!_mobilePattern.hasMatch(state.mobile)) {
      emit(
        state.copyWith(
          status: LoginStatus.failure,
          error: AppStrings.invalidMobile,
        ),
      );
      return;
    }
    emit(state.copyWith(status: LoginStatus.submitting));
    try {
      await _repository.quickLogin(state.mobile);
      emit(state.copyWith(status: LoginStatus.success));
    } catch (e) {
      emit(state.copyWith(status: LoginStatus.failure, error: '$e'));
    }
  }

  Future<void> _onGoogle(
    LoginGoogleSubmitted event,
    Emitter<LoginState> emit,
  ) async {
    emit(state.copyWith(status: LoginStatus.submitting));
    try {
      await _repository.googleLogin();
      emit(state.copyWith(status: LoginStatus.success));
    } catch (e) {
      emit(state.copyWith(status: LoginStatus.failure, error: '$e'));
    }
  }
}
