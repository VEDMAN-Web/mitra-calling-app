import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/daily_summary.dart';
import '../../../data/repositories/partner_repository.dart';

part 'payout_summary_event.dart';
part 'payout_summary_state.dart';

class PayoutSummaryBloc extends Bloc<PayoutSummaryEvent, PayoutSummaryState> {
  PayoutSummaryBloc({required PartnerRepository repository})
    : _repository = repository,
      super(const PayoutSummaryState()) {
    on<PayoutSummaryStarted>((event, emit) async {
      emit(PayoutSummaryState(summary: await _repository.fetchTodaySummary()));
    });
  }

  final PartnerRepository _repository;
}
