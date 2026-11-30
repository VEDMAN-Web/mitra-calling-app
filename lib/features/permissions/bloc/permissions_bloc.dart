import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/permissions/permission_service.dart';
import '../../../data/models/permission_item.dart';
import '../../../data/repositories/permission_repository.dart';

part 'permissions_event.dart';
part 'permissions_state.dart';

class PermissionsBloc extends Bloc<PermissionsEvent, PermissionsState> {
  PermissionsBloc({required PermissionRepository repository})
    : _repository = repository,
      super(const PermissionsState()) {
    on<PermissionsLoaded>(
      (event, emit) =>
          emit(state.copyWith(items: _repository.getPermissions())),
    );
    on<PermissionToggled>((event, emit) {
      emit(
        state.copyWith(
          items: [
            for (final item in state.items)
              item.type == event.type
                  ? item.copyWith(enabled: event.enabled)
                  : item,
          ],
        ),
      );
    });
    on<PermissionsAutoStarted>(_onAutoStarted);
    on<PermissionsAllowPressed>(_onAllow);
    on<PermissionsDenyPressed>(_onDeny);
    on<PermissionsLifecycleChanged>(_onLifecycleChanged);
  }

  final PermissionRepository _repository;

  /// True once the app went to the background while waiting for Settings.
  bool _leftApp = false;

  Future<void> _onAllow(
    PermissionsAllowPressed event,
    Emitter<PermissionsState> emit,
  ) async {
    if (state.isBusy) return;
    emit(state.copyWith(phase: PermissionsPhase.requesting));

    final current = await _repository.currentStatus(
      AppPermission.notifications,
    );
    if (current == PermissionResult.permanentlyDenied) {
      // The OS will not show a dialog any more; Settings is the only way.
      await _goToSettings(emit);
      return;
    }
    await _repository.requestIfNeeded(AppPermission.notifications);
    await _finish(emit);
  }

  /// Same as "Continue", except a notification permission refused for good
  /// earlier is only recorded: Settings never opens without a tap.
  Future<void> _onAutoStarted(
    PermissionsAutoStarted event,
    Emitter<PermissionsState> emit,
  ) async {
    if (state.isBusy || state.phase == PermissionsPhase.completed) return;
    emit(state.copyWith(phase: PermissionsPhase.requesting));
    try {
      // Shows the system dialog only when the OS still allows asking;
      // otherwise the current status is saved as it is.
      await _repository.requestIfNeeded(AppPermission.notifications);
    } catch (_) {}
    await _finish(emit);
  }

  Future<void> _onDeny(
    PermissionsDenyPressed event,
    Emitter<PermissionsState> emit,
  ) async {
    if (state.isBusy) return;
    emit(state.copyWith(phase: PermissionsPhase.requesting));

    final current = await _repository.currentStatus(
      AppPermission.notifications,
    );
    if (current == PermissionResult.granted) {
      await _repository.refreshStatus(AppPermission.notifications);
      await _finish(emit);
    } else {
      await _goToSettings(emit);
    }
  }

  Future<void> _goToSettings(Emitter<PermissionsState> emit) async {
    _leftApp = false;
    emit(state.copyWith(phase: PermissionsPhase.waitingSettings));
    final opened = await _repository.openAppSettings();
    if (!opened) await _finish(emit);
  }

  Future<void> _onLifecycleChanged(
    PermissionsLifecycleChanged event,
    Emitter<PermissionsState> emit,
  ) async {
    if (state.phase != PermissionsPhase.waitingSettings) return;
    if (event.state != AppLifecycleState.resumed) {
      _leftApp = true;
      return;
    }
    if (!_leftApp) return;

    // Back from Settings: record the real notification status, then carry
    // on with camera / microphone. The notification step is not repeated.
    _leftApp = false;
    emit(state.copyWith(phase: PermissionsPhase.requesting));
    await _repository.refreshStatus(AppPermission.notifications);
    await _finish(emit);
  }

  /// Camera and microphone are handled independently; a failure in one
  /// never blocks the other or the login flow.
  Future<void> _finish(Emitter<PermissionsState> emit) async {
    for (final permission in const [
      AppPermission.camera,
      AppPermission.microphone,
    ]) {
      try {
        await _repository.requestIfNeeded(permission);
      } catch (_) {}
    }
    await _repository.markFlowCompleted();
    emit(state.copyWith(phase: PermissionsPhase.completed));
  }
}
