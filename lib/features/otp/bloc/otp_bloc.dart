import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../data/repositories/auth_repository.dart';

part 'otp_event.dart';
part 'otp_state.dart';

/// Verifies the OTP sent to [email] and handles resend with a cooldown.
class OtpBloc extends Bloc<OtpEvent, OtpState> {
  OtpBloc({
    required this._repository,
    required this.email,
    this.resendCooldown = 30,
  }) : super(OtpState(secondsLeft: resendCooldown)) {
    on<OtpChanged>(
      (e, emit) => emit(
        state.copyWith(otp: e.otp, status: OtpStatus.editing, error: null),
      ),
    );
    on<OtpSubmitted>(_onSubmitted);
    on<OtpResendRequested>(_onResend);
    on<_OtpTicked>(
      (e, emit) => emit(state.copyWith(secondsLeft: e.secondsLeft)),
    );
    _startCountdown();
  }

  final AuthRepository _repository;
  final String email;
  final int resendCooldown;
  Timer? _timer;

  static const int length = 6;

  void _startCountdown() {
    _timer?.cancel();
    var left = resendCooldown;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      left--;
      if (left <= 0) t.cancel();
      if (!isClosed) add(_OtpTicked(left.clamp(0, resendCooldown)));
    });
  }

  Future<void> _onSubmitted(OtpSubmitted event, Emitter<OtpState> emit) async {
    if (state.status == OtpStatus.verifying) return;
    if (state.otp.length != length) {
      emit(
        state.copyWith(status: OtpStatus.failure, error: AppStrings.invalidOtp),
      );
      return;
    }
    emit(state.copyWith(status: OtpStatus.verifying, error: null));
    try {
      final session = await _repository.verifyEmailOtp(email, state.otp);
      emit(
        state.copyWith(
          status: OtpStatus.verified,
          nextRoute: AppRoutes.forPartner(session.partner),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: OtpStatus.failure,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }

  Future<void> _onResend(
    OtpResendRequested event,
    Emitter<OtpState> emit,
  ) async {
    if (state.isResending || state.secondsLeft > 0) return;
    emit(state.copyWith(isResending: true, error: null));
    try {
      await _repository.resendEmailOtp(email);
      emit(
        state.copyWith(
          isResending: false,
          secondsLeft: resendCooldown,
          notice: AppStrings.otpResent,
          noticeId: state.noticeId + 1,
        ),
      );
      _startCountdown();
    } catch (e) {
      emit(
        state.copyWith(
          isResending: false,
          status: OtpStatus.failure,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
