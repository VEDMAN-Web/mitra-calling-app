part of 'otp_bloc.dart';

sealed class OtpEvent extends Equatable {
  const OtpEvent();

  @override
  List<Object?> get props => [];
}

class OtpChanged extends OtpEvent {
  const OtpChanged(this.otp);
  final String otp;

  @override
  List<Object?> get props => [otp];
}

class OtpSubmitted extends OtpEvent {
  const OtpSubmitted();
}

class OtpResendRequested extends OtpEvent {
  const OtpResendRequested();
}

class _OtpTicked extends OtpEvent {
  const _OtpTicked(this.secondsLeft);
  final int secondsLeft;

  @override
  List<Object?> get props => [secondsLeft];
}
