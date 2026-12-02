import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/repositories/auth_repository.dart';

part 'email_otp_event.dart';
part 'email_otp_state.dart';

/// Email login, step 2: the 6-digit code. Verify calls
/// `POST /api/auth/email/otp/verify` (the repository saves the session like
/// Quick Login); Resend calls `POST /api/auth/email/otp/resend`. The API
/// documents no resend cooldown, so there is none; a second request is only
/// ignored while one is running.
class EmailOtpBloc extends Bloc<EmailOtpEvent, EmailOtpState> {
  EmailOtpBloc({required AuthRepository authRepository, required this.email})
    : _authRepository = authRepository,
      super(const EmailOtpState()) {
    on<OtpChanged>(_onChanged);
    on<VerifyPressed>(_onVerify);
    on<ResendPressed>(_onResend);
  }

  static const int length = 6;

  final AuthRepository _authRepository;
  final String email;

  static bool isComplete(String code) =>
      code.length == length && RegExp(r'^\d{6}$').hasMatch(code);

  void _onChanged(OtpChanged event, Emitter<EmailOtpState> emit) {
    // Editing clears an earlier error; digits only.
    final code = event.code.replaceAll(RegExp(r'\D'), '');
    emit(
      EmailOtpState(
        code: code.length > length ? code.substring(0, length) : code,
        resendNotice: state.resendNotice,
        resetNotice: state.resetNotice,
      ),
    );
  }

  Future<void> _onVerify(
    VerifyPressed event,
    Emitter<EmailOtpState> emit,
  ) async {
    if (state.isBusy) return;
    if (!isComplete(state.code)) {
      emit(state.copyWith(errorMessage: AppStrings.otpIncomplete));
      return;
    }
    emit(state.copyWith(status: EmailOtpStatus.verifying));
    try {
      await _authRepository.verifyEmailOtp(email, state.code);
      emit(state.copyWith(status: EmailOtpStatus.success));
    } on ApiException catch (e) {
      emit(
        state.copyWith(status: EmailOtpStatus.failure, errorMessage: e.message),
      );
    } catch (_) {
      emit(
        state.copyWith(
          status: EmailOtpStatus.failure,
          errorMessage: 'Something went wrong. Please try again.',
        ),
      );
    }
  }

  Future<void> _onResend(
    ResendPressed event,
    Emitter<EmailOtpState> emit,
  ) async {
    if (state.isBusy) return;
    emit(state.copyWith(status: EmailOtpStatus.resending));
    try {
      await _authRepository.resendEmailOtp(email);
      // The old code stops working: the boxes start empty again.
      emit(
        EmailOtpState(
          resendNotice: state.resendNotice + 1,
          resetNotice: state.resetNotice + 1,
        ),
      );
    } on ApiException catch (e) {
      emit(
        state.copyWith(
          status: EmailOtpStatus.initial,
          resendError: e.message,
          resendNotice: state.resendNotice + 1,
        ),
      );
    } catch (_) {
      emit(
        state.copyWith(
          status: EmailOtpStatus.initial,
          resendError: 'Something went wrong. Please try again.',
          resendNotice: state.resendNotice + 1,
        ),
      );
    }
  }
}
