part of 'payout_summary_bloc.dart';

class PayoutSummaryState extends Equatable {
  const PayoutSummaryState({
    this.date,
    this.summary,
    this.isLoading = true,
    this.error,
  });

  /// Selected day; null means today.
  final DateTime? date;
  final PayoutSummary? summary;
  final bool isLoading;
  final String? error;

  @override
  List<Object?> get props => [date, summary, isLoading, error];
}
