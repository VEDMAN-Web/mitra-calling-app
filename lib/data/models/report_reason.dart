import '../../core/constants/app_strings.dart';

/// Fixed reasons the Report Partner API accepts (`reason`); shown as a
/// dropdown picker, never free text.
enum ReportReason {
  underage,
  sexualHarassment,
  abusive,
  spam,
  fakeProfile,
  other,
}

extension ReportReasonApi on ReportReason {
  /// The exact value the API expects.
  String get apiValue => switch (this) {
    ReportReason.underage => 'underage',
    ReportReason.sexualHarassment => 'sexual_harassment',
    ReportReason.abusive => 'abusive',
    ReportReason.spam => 'spam',
    ReportReason.fakeProfile => 'fake_profile',
    ReportReason.other => 'other',
  };

  /// Shown in the reason dropdown; never the raw [apiValue].
  String get label => switch (this) {
    ReportReason.underage => AppStrings.reasonUnderageUser,
    ReportReason.sexualHarassment => AppStrings.reasonSexualHarassment,
    ReportReason.abusive => AppStrings.reasonAbusiveBehavior,
    ReportReason.spam => AppStrings.reasonSpam,
    ReportReason.fakeProfile => AppStrings.reasonFakeProfile,
    ReportReason.other => AppStrings.reasonOther,
  };
}
