part of 'email_otp_bloc.dart';

sealed class EmailOtpEvent extends Equatable {
  const EmailOtpEvent();

  @override
  List<Object?> get props => [];
}

/// The digits typed so far (0 to 6).
class OtpChanged extends EmailOtpEvent {
  const OtpChanged(this.code);

  final String code;

  @override
  List<Object?> get props => [code];
}

/// "Verify OTP" was pressed.
class VerifyPressed extends EmailOtpEvent {
  const VerifyPressed();
}

/// "Resend OTP" was pressed.
class ResendPressed extends EmailOtpEvent {
  const ResendPressed();
}
