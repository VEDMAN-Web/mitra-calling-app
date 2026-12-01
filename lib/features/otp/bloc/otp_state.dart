part of 'otp_bloc.dart';

enum OtpStatus { editing, verifying, verified, failure }

class OtpState extends Equatable {
  const OtpState({
    this.otp = '',
    this.status = OtpStatus.editing,
    this.secondsLeft = 0,
    this.isResending = false,
    this.error,
    this.notice,
    this.noticeId = 0,
    this.nextRoute,
  });

  final String otp;
  final OtpStatus status;

  /// Seconds until "Resend" is enabled again.
  final int secondsLeft;
  final bool isResending;
  final String? error;

  /// One-off success message (e.g. OTP resent), keyed by [noticeId].
  final String? notice;
  final int noticeId;

  /// Where to go after a successful login.
  final String? nextRoute;

  static const Object _keep = Object();

  OtpState copyWith({
    String? otp,
    OtpStatus? status,
    int? secondsLeft,
    bool? isResending,
    Object? error = _keep,
    String? notice,
    int? noticeId,
    String? nextRoute,
  }) => OtpState(
    otp: otp ?? this.otp,
    status: status ?? this.status,
    secondsLeft: secondsLeft ?? this.secondsLeft,
    isResending: isResending ?? this.isResending,
    error: identical(error, _keep) ? this.error : error as String?,
    notice: notice ?? this.notice,
    noticeId: noticeId ?? this.noticeId,
    nextRoute: nextRoute ?? this.nextRoute,
  );

  @override
  List<Object?> get props => [
    otp,
    status,
    secondsLeft,
    isResending,
    error,
    notice,
    noticeId,
    nextRoute,
  ];
}
