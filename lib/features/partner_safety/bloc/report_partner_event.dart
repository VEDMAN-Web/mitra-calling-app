part of 'report_partner_bloc.dart';

sealed class ReportPartnerEvent extends Equatable {
  const ReportPartnerEvent();

  @override
  List<Object?> get props => [];
}

/// A reason was picked in the list.
class ReportReasonSelected extends ReportPartnerEvent {
  const ReportReasonSelected(this.reason);

  final ReportReason reason;

  @override
  List<Object?> get props => [reason];
}

/// The optional free-text note changed.
class ReportNoteChanged extends ReportPartnerEvent {
  const ReportNoteChanged(this.note);

  final String note;

  @override
  List<Object?> get props => [note];
}

/// The report was submitted.
class ReportSubmitted extends ReportPartnerEvent {
  const ReportSubmitted();
}
