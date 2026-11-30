part of 'permissions_bloc.dart';

enum PermissionsPhase { idle, requesting, waitingSettings, completed }

class PermissionsState extends Equatable {
  const PermissionsState({
    this.items = const [],
    this.phase = PermissionsPhase.idle,
  });

  final List<PermissionItem> items;
  final PermissionsPhase phase;

  bool get isBusy =>
      phase == PermissionsPhase.requesting ||
      phase == PermissionsPhase.waitingSettings;

  PermissionsState copyWith({
    List<PermissionItem>? items,
    PermissionsPhase? phase,
  }) =>
      PermissionsState(items: items ?? this.items, phase: phase ?? this.phase);

  @override
  List<Object?> get props => [items, phase];
}
