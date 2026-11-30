part of 'login_bloc.dart';

enum LoginStatus {
  initial,
  needsAgreement,
  loading,
  success,
  failure,
  moreOptions,
}

class LoginState extends Equatable {
  const LoginState({
    this.status = LoginStatus.initial,
    this.errorMessage,
    this.agreed = false,
  });

  final LoginStatus status;
  final String? errorMessage;

  /// Terms & Conditions checkbox / agreement dialog result.
  final bool agreed;

  bool get isLoading => status == LoginStatus.loading;

  /// The dialog is open or the API call is running.
  bool get isBusy => isLoading || status == LoginStatus.needsAgreement;

  LoginState copyWith({
    LoginStatus? status,
    String? errorMessage,
    bool? agreed,
  }) => LoginState(
    status: status ?? this.status,
    errorMessage: errorMessage,
    agreed: agreed ?? this.agreed,
  );

  @override
  List<Object?> get props => [status, errorMessage, agreed];
}
