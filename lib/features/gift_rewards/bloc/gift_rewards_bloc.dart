import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/daily_summary.dart';
import '../../../data/models/gift_record.dart';
import '../../../data/repositories/partner_repository.dart';

part 'gift_rewards_event.dart';
part 'gift_rewards_state.dart';

class GiftRewardsBloc extends Bloc<GiftRewardsEvent, GiftRewardsState> {
  GiftRewardsBloc({required PartnerRepository repository})
    : _repository = repository,
      super(const GiftRewardsState()) {
    on<GiftRewardsStarted>((event, emit) async {
      final summary = await _repository.fetchTodaySummary();
      final gifts = await _repository.fetchTodayGifts();
      emit(GiftRewardsState(summary: summary, gifts: gifts));
    });
  }

  final PartnerRepository _repository;
}
