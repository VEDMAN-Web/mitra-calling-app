part of 'report_partner_bloc.dart';

enum ReportPartnerStatus {
  initial,
  loading,
  success,

  /// 409: this user already has an open report against this partner.
  alreadyReported,
  failure,
}

class ReportPartnerState extends Equatable {
  const ReportPartnerState({
    this.reason,
    this.note = '',
    this.status = ReportPartnerStatus.initial,
    this.errorMessage,
  });

  final ReportReason? reason;

  /// The custom reason text; only meaningful (and required) when [reason]
  /// is [ReportReason.other].
  final String note;
  final ReportPartnerStatus status;

  /// Set on [ReportPartnerStatus.failure] or [ReportPartnerStatus.alreadyReported].
  final String? errorMessage;

  bool get isLoading => status == ReportPartnerStatus.loading;
  bool get isOtherReason => reason == ReportReason.other;

  bool get canSubmit =>
      reason != null &&
      !isLoading &&
      (!isOtherReason || note.trim().isNotEmpty);

  ReportPartnerState copyWith({
    ReportReason? reason,
    String? note,
    ReportPartnerStatus? status,
    String? errorMessage,
  }) => ReportPartnerState(
    reason: reason ?? this.reason,
    note: note ?? this.note,
    status: status ?? this.status,
    errorMessage: errorMessage ?? this.errorMessage,
  );

  @override
  List<Object?> get props => [reason, note, status, errorMessage];
}
