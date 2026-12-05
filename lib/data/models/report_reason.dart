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
    ReportReason.underage => 'Underage User',
    ReportReason.sexualHarassment => 'Sexual Harassment',
    ReportReason.abusive => 'Abusive Behavior',
    ReportReason.spam => 'Spam',
    ReportReason.fakeProfile => 'Fake Profile',
    ReportReason.other => 'Other',
  };
}
