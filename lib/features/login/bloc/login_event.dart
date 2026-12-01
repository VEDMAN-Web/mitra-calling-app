part of 'login_bloc.dart';

sealed class LoginEvent extends Equatable {
  const LoginEvent();

  @override
  List<Object?> get props => [];
}

class LoginMobileChanged extends LoginEvent {
  const LoginMobileChanged(this.mobile);
  final String mobile;

  @override
  List<Object?> get props => [mobile];
}

class LoginCountryChanged extends LoginEvent {
  const LoginCountryChanged(this.country);
  final CountryCode country;

  @override
  List<Object?> get props => [country];
}

/// Continue tapped (or the keyboard's done key).
class LoginQuickSubmitted extends LoginEvent {
  const LoginQuickSubmitted();
}

class LoginGoogleSubmitted extends LoginEvent {
  const LoginGoogleSubmitted();
}
