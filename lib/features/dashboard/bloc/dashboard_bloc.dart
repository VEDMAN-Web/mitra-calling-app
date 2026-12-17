import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/earnings_models.dart';
import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/partner_repository.dart';

part 'dashboard_event.dart';
part 'dashboard_state.dart';

class DashboardBloc extends Bloc<DashboardEvent, DashboardState> {
  /// [reconnected] fires when the realtime connection comes back after a
  /// drop; the status is re-read then so it never shows a stale value.
  DashboardBloc({
    required this._repository,
    Stream<void> reconnected = const Stream.empty(),
    Stream<void> earningsUpdated = const Stream.empty(),
  }) : super(const DashboardState()) {
    on<DashboardStarted>(_onStarted);
    on<DashboardOnlineToggled>(_onToggled);
    on<DashboardStatusRefreshed>(_onStatusRefreshed);
    _reconnected = reconnected.listen(
      (_) => add(const DashboardStatusRefreshed()),
    );
    _earningsUpdated = earningsUpdated.listen(
      (_) => add(const DashboardStatusRefreshed()),
    );
  }

  final PartnerRepository _repository;
  late final StreamSubscription<void> _reconnected;
  late final StreamSubscription<void> _earningsUpdated;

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
    // The status only changes once the server confirms: until then the
    // switch shows progress and keeps the status the server last reported.
    emit(state.copyWith(isToggling: true));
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
          isToggling: false,
          actionError: ApiException.messageOf(e),
          actionErrorId: state.actionErrorId + 1,
        ),
      );
    }
  }

  Future<void> _onStatusRefreshed(
    DashboardStatusRefreshed event,
    Emitter<DashboardState> emit,
  ) async {
    // Not while a change or the first load is in flight: those settle it.
    if (state.isToggling || state.isRefreshing || state.summary == null) return;
    try {
      final todayFuture = _repository.fetchStatus();
      final giftsFuture = _repository.fetchGiftSummary();
      await Future.wait([todayFuture, giftsFuture]);
      // A toggle that started meanwhile has the newer answer.
      if (state.isToggling) return;
      final today = await todayFuture;
      emit(
        state.copyWith(
          summary: today,
          gifts: await giftsFuture,
          isOnline: today.isOnline,
        ),
      );
    } catch (_) {
      // Keep showing the last known status; the next reconnect tries again.
    }
  }

  @override
  Future<void> close() async {
    await _reconnected.cancel();
    await _earningsUpdated.cancel();
    return super.close();
  }
}
