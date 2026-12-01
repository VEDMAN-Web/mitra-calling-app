part of 'payout_summary_bloc.dart';

sealed class PayoutSummaryEvent extends Equatable {
  const PayoutSummaryEvent();

  @override
  List<Object?> get props => [];
}

/// Loads (or reloads) the selected day.
class PayoutSummaryStarted extends PayoutSummaryEvent {
  const PayoutSummaryStarted();
}

class PayoutSummaryDateChanged extends PayoutSummaryEvent {
  const PayoutSummaryDateChanged(this.date);
  final DateTime date;

  @override
  List<Object?> get props => [date];
}
