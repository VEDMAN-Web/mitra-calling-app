import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/earnings_models.dart';
import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/partner_repository.dart';

part 'dashboard_event.dart';
part 'dashboard_state.dart';

class DashboardBloc extends Bloc<DashboardEvent, DashboardState> {
  DashboardBloc({required this._repository}) : super(const DashboardState()) {
    on<DashboardStarted>(_onStarted);
    on<DashboardOnlineToggled>(_onToggled);
  }

  final PartnerRepository _repository;

  /// Also used for pull-to-refresh and retry.
  Future<void> _onStarted(
    DashboardStarted event,
    Emitter<DashboardState> emit,
  ) async {
    if (state.isRefreshing) return;
    emit(state.copyWith(isRefreshing: true, error: null));
    try {
      final profile = _repository.fetchProfile();
      final summary = _repository.fetchDashboard();
      final gifts = _repository.fetchGiftSummary();
      // Runs in parallel and throws the first failure.
      await Future.wait([profile, summary, gifts]);
      final today = await summary;
      emit(
        state.copyWith(
          profile: await profile,
          summary: today,
          gifts: await gifts,
          isOnline: today.isOnline,
          isRefreshing: false,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(isRefreshing: false, error: ApiException.messageOf(e)),
      );
    }
  }

  Future<void> _onToggled(
    DashboardOnlineToggled event,
    Emitter<DashboardState> emit,
  ) async {
    if (state.isToggling || event.online == state.isOnline) return;
    final previous = state.isOnline;
    // Flip right away; roll back if the server refuses.
    emit(state.copyWith(isOnline: event.online, isToggling: true));
    try {
      final online = await _repository.setOnline(event.online);
      emit(
        state.copyWith(
          isOnline: online,
          isToggling: false,
          toggleCount: state.toggleCount + 1,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          isOnline: previous,
          isToggling: false,
          actionError: ApiException.messageOf(e),
          actionErrorId: state.actionErrorId + 1,
        ),
      );
    }
  }
}
