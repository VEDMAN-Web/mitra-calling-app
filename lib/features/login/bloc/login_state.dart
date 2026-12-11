part of 'login_bloc.dart';

enum LoginStatus { initial, submitting, success, failure }

class LoginState extends Equatable {
  const LoginState({
    this.email = '',
    this.status = LoginStatus.initial,
    this.error,
    this.showValidation = false,
  });

  final String email;
  final LoginStatus status;

  /// API failure message.
  final String? error;

  /// Show the validation message even before Continue is tapped once an
  /// invalid address has been attempted.
  final bool showValidation;

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  bool get isValid => _emailPattern.hasMatch(email.trim());

  /// Message under the field, or null when there is nothing to say.
  String? get validationMessage {
    if (isValid || !showValidation) return null;
    return email.trim().isEmpty
        ? AppStrings.emailRequired
        : AppStrings.invalidEmail;
  }

  LoginState copyWith({
    String? email,
    LoginStatus? status,
    String? error,
    bool? showValidation,
  }) => LoginState(
    email: email ?? this.email,
    status: status ?? this.status,
    error: error,
    showValidation: showValidation ?? this.showValidation,
  );

  @override
  List<Object?> get props => [email, status, error, showValidation];
}
