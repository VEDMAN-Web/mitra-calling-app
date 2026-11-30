part of 'permissions_bloc.dart';

sealed class PermissionsEvent extends Equatable {
  const PermissionsEvent();

  @override
  List<Object?> get props => [];
}

class PermissionsLoaded extends PermissionsEvent {
  const PermissionsLoaded();
}

class PermissionToggled extends PermissionsEvent {
  const PermissionToggled(this.type, this.enabled);

  final PermissionType type;
  final bool enabled;

  @override
  List<Object?> get props => [type, enabled];
}

/// "Continue": request notification permission, then camera and microphone.
class PermissionsAllowPressed extends PermissionsEvent {
  const PermissionsAllowPressed();
}

/// The sheet finished opening: the notification permission is requested
/// right away, without waiting for "Continue" or "Not now". The system
/// dialog still asks the user (Android 13+ / iOS); its answer is recorded
/// as given. Camera and microphone follow as after "Continue".
class PermissionsAutoStarted extends PermissionsEvent {
  const PermissionsAutoStarted();
}

/// "Not now": send the user to app settings for notifications.
class PermissionsDenyPressed extends PermissionsEvent {
  const PermissionsDenyPressed();
}

/// Forwarded from the app lifecycle (used to detect return from Settings).
class PermissionsLifecycleChanged extends PermissionsEvent {
  const PermissionsLifecycleChanged(this.state);

  final AppLifecycleState state;

  @override
  List<Object?> get props => [state];
}
