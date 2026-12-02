import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/repositories/auth_repository.dart';

part 'email_login_event.dart';
part 'email_login_state.dart';

/// Email login, step 1: validate the address, (once) the terms, then
/// `POST /api/auth/email/otp/request`. The screen opens the OTP screen only
/// after a successful answer ([EmailLoginStatus.sent]).
class EmailLoginBloc extends Bloc<EmailLoginEvent, EmailLoginState> {
  EmailLoginBloc({required AuthRepository authRepository, bool agreed = false})
    : _authRepository = authRepository,
      super(EmailLoginState(agreed: agreed)) {
    on<EmailChanged>(
      // Typing clears the validation / server message.
      (event, emit) =>
          emit(EmailLoginState(email: event.email, agreed: state.agreed)),
    );
    on<SendOtpPressed>(_onSendPressed);
    on<EmailTermsAccepted>(_onTermsAccepted);
    on<EmailTermsDeclined>(
      (_, emit) => emit(state.copyWith(status: EmailLoginStatus.initial)),
    );
    on<EmailOtpSentHandled>(
      (_, emit) => emit(state.copyWith(status: EmailLoginStatus.initial)),
    );
  }

  final AuthRepository _authRepository;

  /// A simple address check: something@something.tld, no spaces.
  static final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  /// The message for an invalid address, or null when it is fine.
  static String? validate(String email) {
    final value = email.trim();
    if (value.isEmpty) return AppStrings.emailRequired;
    if (!_emailPattern.hasMatch(value)) return AppStrings.emailInvalid;
    return null;
  }

  Future<void> _onSendPressed(
    SendOtpPressed event,
    Emitter<EmailLoginState> emit,
  ) async {
    if (state.isBusy) return;
    final problem = validate(state.email);
    if (problem != null) {
      emit(state.copyWith(validationError: problem));
      return;
    }
    if (!state.agreed) {
      emit(state.copyWith(status: EmailLoginStatus.needsAgreement));
      return;
    }
    await _send(emit);
  }

  Future<void> _onTermsAccepted(
    EmailTermsAccepted event,
    Emitter<EmailLoginState> emit,
  ) async {
    emit(state.copyWith(agreed: true));
    await _send(emit);
  }

  Future<void> _send(Emitter<EmailLoginState> emit) async {
    if (state.status == EmailLoginStatus.sending) return;
    final email = state.email.trim();
    emit(state.copyWith(status: EmailLoginStatus.sending));
    try {
      final sent = await _authRepository.requestEmailOtp(email);
      emit(
        state.copyWith(
          status: EmailLoginStatus.sent,
          expiresInMinutes: sent.expiresInMinutes,
        ),
      );
    } on ApiException catch (e) {
      emit(
        state.copyWith(
          status: EmailLoginStatus.failure,
          errorMessage: e.message,
        ),
      );
    } catch (_) {
      emit(
        state.copyWith(
          status: EmailLoginStatus.failure,
          errorMessage: 'Something went wrong. Please try again.',
        ),
      );
    }
  }
}
