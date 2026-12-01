part of 'login_bloc.dart';

enum LoginStatus { initial, submitting, success, failure }

class LoginState extends Equatable {
  const LoginState({
    this.mobile = '',
    this.status = LoginStatus.initial,
    this.error,
  });

  final String mobile;
  final LoginStatus status;
  final String? error;

  LoginState copyWith({String? mobile, LoginStatus? status, String? error}) =>
      LoginState(
        mobile: mobile ?? this.mobile,
        status: status ?? this.status,
        error: error,
      );

  @override
  List<Object?> get props => [mobile, status, error];
}
