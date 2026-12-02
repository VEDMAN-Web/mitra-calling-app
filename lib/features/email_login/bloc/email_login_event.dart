part of 'email_login_bloc.dart';

sealed class EmailLoginEvent extends Equatable {
  const EmailLoginEvent();

  @override
  List<Object?> get props => [];
}

class EmailChanged extends EmailLoginEvent {
  const EmailChanged(this.email);

  final String email;

  @override
  List<Object?> get props => [email];
}

/// "Send OTP" was pressed.
class SendOtpPressed extends EmailLoginEvent {
  const SendOtpPressed();
}

/// "Agree and continue" on the agreement dialog.
class EmailTermsAccepted extends EmailLoginEvent {
  const EmailTermsAccepted();
}

/// The agreement dialog was closed without agreeing.
class EmailTermsDeclined extends EmailLoginEvent {
  const EmailTermsDeclined();
}

/// The OTP screen was opened: back here, Send OTP works again.
class EmailOtpSentHandled extends EmailLoginEvent {
  const EmailOtpSentHandled();
}
