import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/repositories/auth_repository.dart';

part 'login_event.dart';
part 'login_state.dart';

/// Quick Login order: agreement -> API call -> Home. (The permissions sheet
/// is shown later, on Home.)
class LoginBloc extends Bloc<LoginEvent, LoginState> {
  LoginBloc({required AuthRepository authRepository})
    : _authRepository = authRepository,
      super(const LoginState()) {
    on<QuickLoginPressed>(_onQuickLoginPressed);
    on<TermsToggled>(
      (event, emit) => emit(state.copyWith(agreed: event.agreed)),
    );
    on<TermsAccepted>(_onTermsAccepted);
    on<TermsDeclined>(
      (event, emit) => emit(state.copyWith(status: LoginStatus.initial)),
    );
    on<MoreOptionsPressed>(
      (event, emit) => emit(state.copyWith(status: LoginStatus.moreOptions)),
    );
    on<MoreOptionsHandled>(
      (event, emit) => emit(state.copyWith(status: LoginStatus.initial)),
    );
  }

  final AuthRepository _authRepository;

  Future<void> _onQuickLoginPressed(
    QuickLoginPressed event,
    Emitter<LoginState> emit,
  ) async {
    if (state.isBusy) return;
    if (!state.agreed) {
      emit(state.copyWith(status: LoginStatus.needsAgreement));
    } else {
      // Already agreed (checkbox or "Agree and continue"): no dialog again.
      await _login(emit);
    }
  }

  /// "Agree and continue": call the login API right away.
  Future<void> _onTermsAccepted(
    TermsAccepted event,
    Emitter<LoginState> emit,
  ) async {
    emit(state.copyWith(agreed: true));
    await _login(emit);
  }

  Future<void> _login(Emitter<LoginState> emit) async {
    if (state.isLoading) return; // never two login calls at once
    emit(state.copyWith(status: LoginStatus.loading));
    try {
      await _authRepository.quickLogin();
      emit(state.copyWith(status: LoginStatus.success));
    } on ApiException catch (e) {
      emit(
        state.copyWith(status: LoginStatus.failure, errorMessage: e.message),
      );
    } catch (_) {
      emit(
        state.copyWith(
          status: LoginStatus.failure,
          errorMessage: AppStrings.somethingWentWrong,
        ),
      );
    }
  }
}
