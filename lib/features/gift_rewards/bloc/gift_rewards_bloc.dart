import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/earnings_models.dart';
import '../../../data/models/gift_record.dart';
import '../../../data/models/paginated_list.dart';
import '../../../data/repositories/partner_repository.dart';

part 'gift_rewards_event.dart';
part 'gift_rewards_state.dart';

/// Today's gift totals plus the paginated gift history.
class GiftRewardsBloc extends Bloc<GiftRewardsEvent, GiftRewardsState> {
  GiftRewardsBloc({
    required this._repository,
    Stream<void> giftReceived = const Stream.empty(),
  }) : super(const GiftRewardsState()) {
    on<GiftRewardsStarted>(_onStarted);
    on<GiftRewardsMoreRequested>(_onMore);
    _giftSub = giftReceived.listen((_) => add(const GiftRewardsStarted()));
  }

  final PartnerRepository _repository;
  late final StreamSubscription<void> _giftSub;

  /// Also used for refresh and retry.
  Future<void> _onStarted(
    GiftRewardsStarted event,
    Emitter<GiftRewardsState> emit,
  ) async {
    if (state.isRefreshing) return;
    emit(state.copyWith(isRefreshing: true, error: null));
    try {
      final summary = _repository.fetchGiftSummary();
      final gifts = _repository.fetchGifts(limit: ApiConfig.pageSize);
      await Future.wait([summary, gifts]);
      emit(
        state.copyWith(
          summary: await summary,
          gifts: state.gifts.withPage(await gifts, reset: true),
          isRefreshing: false,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(isRefreshing: false, error: ApiException.messageOf(e)),
      );
    }
  }

  Future<void> _onMore(
    GiftRewardsMoreRequested event,
    Emitter<GiftRewardsState> emit,
  ) async {
    if (!state.gifts.canLoadMore || state.isRefreshing) return;
    emit(state.copyWith(gifts: state.gifts.loadingMore(true)));
    try {
      final page = await _repository.fetchGifts(
        page: state.gifts.nextPage,
        limit: ApiConfig.pageSize,
      );
      emit(state.copyWith(gifts: state.gifts.withPage(page)));
    } catch (_) {
      // Keep what is loaded; scrolling again retries.
      emit(state.copyWith(gifts: state.gifts.loadingMore(false)));
    }
  }

  @override
  Future<void> close() async {
    await _giftSub.cancel();
    return super.close();
  }
}
