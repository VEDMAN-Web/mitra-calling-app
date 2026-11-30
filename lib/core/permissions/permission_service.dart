import 'package:permission_handler/permission_handler.dart';

enum AppPermission { notifications, camera, microphone }

enum PermissionResult { granted, denied, permanentlyDenied }

/// Thin wrapper over `permission_handler` (also makes it easy to fake in tests).
class PermissionService {
  Permission _map(AppPermission permission) => switch (permission) {
    AppPermission.notifications => Permission.notification,
    AppPermission.camera => Permission.camera,
    AppPermission.microphone => Permission.microphone,
  };

  PermissionResult _toResult(PermissionStatus status) => switch (status) {
    PermissionStatus.granted ||
    PermissionStatus.limited ||
    PermissionStatus.provisional => PermissionResult.granted,
    PermissionStatus.denied => PermissionResult.denied,
    PermissionStatus.permanentlyDenied ||
    PermissionStatus.restricted => PermissionResult.permanentlyDenied,
  };

  /// Current real status, without showing any dialog.
  Future<PermissionResult> status(AppPermission permission) async =>
      _toResult(await _map(permission).status);

  /// Shows the system permission dialog (when the OS allows it).
  Future<PermissionResult> request(AppPermission permission) async =>
      _toResult(await _map(permission).request());

  /// Opens this app's page in system settings.
  Future<bool> openSettings() => openAppSettings();
}
