part of 'payout_summary_bloc.dart';

class PayoutSummaryState extends Equatable {
  const PayoutSummaryState({this.summary});

  final DailySummary? summary;

  @override
  List<Object?> get props => [summary];
}
