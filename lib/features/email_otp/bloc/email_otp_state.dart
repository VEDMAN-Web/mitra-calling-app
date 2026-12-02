part of 'email_otp_bloc.dart';

enum EmailOtpStatus { initial, verifying, success, failure, resending }

class EmailOtpState extends Equatable {
  const EmailOtpState({
    this.code = '',
    this.status = EmailOtpStatus.initial,
    this.errorMessage,
    this.resendError,
    this.resendNotice = 0,
    this.resetNotice = 0,
  });

  /// The digits typed so far.
  final String code;
  final EmailOtpStatus status;

  /// Wrong / expired code, incomplete code or a network error (shown under
  /// the boxes).
  final String? errorMessage;

  /// Why the last resend failed; null after a successful one.
  final String? resendError;

  /// New each time a resend finished (the screen shows its result once).
  final int resendNotice;

  /// New each time the boxes must be emptied (after a resend).
  final int resetNotice;

  bool get isVerifying => status == EmailOtpStatus.verifying;
  bool get isResending => status == EmailOtpStatus.resending;
  bool get isBusy => isVerifying || isResending;

  /// All 6 digits are in: Verify may be pressed.
  bool get canVerify => EmailOtpBloc.isComplete(code) && !isBusy;

  EmailOtpState copyWith({
    String? code,
    EmailOtpStatus? status,
    String? errorMessage,
    String? resendError,
    int? resendNotice,
    int? resetNotice,
  }) => EmailOtpState(
    code: code ?? this.code,
    status: status ?? this.status,
    errorMessage: errorMessage,
    resendError: resendError,
    resendNotice: resendNotice ?? this.resendNotice,
    resetNotice: resetNotice ?? this.resetNotice,
  );

  @override
  List<Object?> get props => [
    code,
    status,
    errorMessage,
    resendError,
    resendNotice,
    resetNotice,
  ];
}
