part of 'email_login_bloc.dart';

enum EmailLoginStatus { initial, needsAgreement, sending, sent, failure }

class EmailLoginState extends Equatable {
  const EmailLoginState({
    this.email = '',
    this.status = EmailLoginStatus.initial,
    this.validationError,
    this.errorMessage,
    this.agreed = false,
    this.expiresInMinutes,
  });

  final String email;
  final EmailLoginStatus status;

  /// Empty / invalid address (shown under the field).
  final String? validationError;

  /// The API's or network's message after a failed request.
  final String? errorMessage;

  /// Terms accepted (checkbox on Login, or the dialog here).
  final bool agreed;

  /// How long the sent code works, when the server said.
  final int? expiresInMinutes;

  bool get isSending => status == EmailLoginStatus.sending;

  /// The agreement dialog is open or the request is running.
  bool get isBusy => isSending || status == EmailLoginStatus.needsAgreement;

  EmailLoginState copyWith({
    String? email,
    EmailLoginStatus? status,
    String? validationError,
    String? errorMessage,
    bool? agreed,
    int? expiresInMinutes,
  }) => EmailLoginState(
    email: email ?? this.email,
    status: status ?? this.status,
    validationError: validationError,
    errorMessage: errorMessage,
    agreed: agreed ?? this.agreed,
    expiresInMinutes: expiresInMinutes ?? this.expiresInMinutes,
  );

  @override
  List<Object?> get props => [
    email,
    status,
    validationError,
    errorMessage,
    agreed,
    expiresInMinutes,
  ];
}
