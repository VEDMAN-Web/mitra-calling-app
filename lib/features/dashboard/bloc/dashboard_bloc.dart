import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/daily_summary.dart';
import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/partner_repository.dart';

part 'dashboard_event.dart';
part 'dashboard_state.dart';

class DashboardBloc extends Bloc<DashboardEvent, DashboardState> {
  DashboardBloc({required PartnerRepository repository})
    : _repository = repository,
      super(const DashboardState()) {
    on<DashboardStarted>(_onStarted);
    on<DashboardOnlineToggled>(_onToggled);
  }

  final PartnerRepository _repository;

  Future<void> _onStarted(
    DashboardStarted event,
    Emitter<DashboardState> emit,
  ) async {
    final profile = await _repository.fetchProfile();
    final summary = await _repository.fetchTodaySummary();
    final online = await _repository.fetchOnlineStatus();
    emit(DashboardState(profile: profile, summary: summary, isOnline: online));
  }

  Future<void> _onToggled(
    DashboardOnlineToggled event,
    Emitter<DashboardState> emit,
  ) async {
    final previous = state.isOnline;
    // Flip right away; roll back if the server refuses.
    emit(state.copyWith(isOnline: event.online));
    try {
      emit(state.copyWith(isOnline: await _repository.setOnline(event.online)));
    } catch (_) {
      emit(state.copyWith(isOnline: previous));
    }
  }
}
