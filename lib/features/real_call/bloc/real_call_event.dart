part of 'real_call_bloc.dart';

sealed class RealCallEvent extends Equatable {
  const RealCallEvent();

  @override
  List<Object?> get props => [];
}

/// A real call with [profile] should start (the videos API said `real`).
class RealCallRequested extends RealCallEvent {
  const RealCallRequested(this.profile);

  final ProfileModel profile;

  @override
  List<Object?> get props => [profile];
}

/// End (or cancel while ringing) was pressed.
class RealCallEndPressed extends RealCallEvent {
  const RealCallEndPressed();
}

class RealCallMuteToggled extends RealCallEvent {
  const RealCallMuteToggled();
}

class RealCallCameraFlipped extends RealCallEvent {
  const RealCallCameraFlipped();
}

class _RealCallSocketEvent extends RealCallEvent {
  const _RealCallSocketEvent(this.event);

  final CallSocketEvent event;

  @override
  List<Object?> get props => [event.name, event.data];
}

class _RealCallEngineEvent extends RealCallEvent {
  const _RealCallEngineEvent(this.event);

  final RealCallEngineEvent event;
}

class _RealCallTick extends RealCallEvent {
  const _RealCallTick();
}
