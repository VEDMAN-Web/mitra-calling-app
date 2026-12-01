part of 'payout_summary_bloc.dart';

sealed class PayoutSummaryEvent extends Equatable {
  const PayoutSummaryEvent();

  @override
  List<Object?> get props => [];
}

class PayoutSummaryStarted extends PayoutSummaryEvent {
  const PayoutSummaryStarted();
}
