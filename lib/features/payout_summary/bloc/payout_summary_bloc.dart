import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/earnings_models.dart';
import '../../../data/repositories/partner_repository.dart';

part 'payout_summary_event.dart';
part 'payout_summary_state.dart';

class PayoutSummaryBloc extends Bloc<PayoutSummaryEvent, PayoutSummaryState> {
  PayoutSummaryBloc({required this._repository})
    : super(const PayoutSummaryState()) {
    on<PayoutSummaryStarted>((event, emit) => _load(emit, state.date));
    on<PayoutSummaryDateChanged>((event, emit) => _load(emit, event.date));
  }

  final PartnerRepository _repository;

  /// Loads [date] (today when null).
  Future<void> _load(Emitter<PayoutSummaryState> emit, DateTime? date) async {
    emit(
      PayoutSummaryState(date: date, summary: state.summary, isLoading: true),
    );
    try {
      final summary = await _repository.fetchPayout(date: date);
      // A newer day was picked while this one loaded.
      if (state.date != date) return;
      emit(PayoutSummaryState(date: date, summary: summary));
    } catch (e) {
      if (state.date != date) return;
      emit(
        PayoutSummaryState(
          date: date,
          summary: state.summary,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }
}
