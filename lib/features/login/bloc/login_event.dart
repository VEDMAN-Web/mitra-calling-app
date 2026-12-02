part of 'login_bloc.dart';

sealed class LoginEvent extends Equatable {
  const LoginEvent();

  @override
  List<Object?> get props => [];
}

class QuickLoginPressed extends LoginEvent {
  const QuickLoginPressed();
}

class TermsToggled extends LoginEvent {
  const TermsToggled(this.agreed);

  final bool agreed;

  @override
  List<Object?> get props => [agreed];
}

/// User tapped "Agree and continue" on the agreement dialog.
class TermsAccepted extends LoginEvent {
  const TermsAccepted();
}

/// Agreement dialog was closed without agreeing.
class TermsDeclined extends LoginEvent {
  const TermsDeclined();
}

class MoreOptionsPressed extends LoginEvent {
  const MoreOptionsPressed();
}

/// The email login screen was opened: the button can be pressed again.
class MoreOptionsHandled extends LoginEvent {
  const MoreOptionsHandled();
}
