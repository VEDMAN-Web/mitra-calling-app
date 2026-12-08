import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_strings.dart';
import '../../core/permissions/permission_service.dart';
import '../models/permission_item.dart';

class PermissionRepository {
  PermissionRepository({
    required PermissionService service,
    required SharedPreferences prefs,
  }) : _service = service,
       _prefs = prefs;

  static const String _flowCompletedKey = 'permission_flow_completed';
  static String _decisionKey(AppPermission p) =>
      'permission_decision_${p.name}';

  final PermissionService _service;
  final SharedPreferences _prefs;

  List<PermissionItem> getPermissions() => [
    PermissionItem(
      type: PermissionType.camera,
      title: AppStrings.permissionCamera,
      description: AppStrings.permissionCameraDesc,
    ),
    PermissionItem(
      type: PermissionType.microphone,
      title: AppStrings.permissionMicrophone,
      description: AppStrings.permissionMicrophoneDesc,
    ),
    PermissionItem(
      type: PermissionType.notifications,
      title: AppStrings.permissionNotifications,
      description: AppStrings.permissionNotificationsDesc,
      enabled: true,
    ),
  ];

  /// True once the user has been through the permissions sheet.
  /// The sheet is never shown again after this.
  bool get isFlowCompleted => _prefs.getBool(_flowCompletedKey) ?? false;

  Future<void> markFlowCompleted() => _prefs.setBool(_flowCompletedKey, true);

  /// Last decision saved for [permission], or null if never asked.
  PermissionResult? savedDecision(AppPermission permission) {
    final name = _prefs.getString(_decisionKey(permission));
    for (final value in PermissionResult.values) {
      if (value.name == name) return value;
    }
    return null;
  }

  /// Reads the real OS status without storing anything or showing a dialog.
  Future<PermissionResult> currentStatus(AppPermission permission) =>
      _service.status(permission);

  /// Reads the real OS status and stores it as the user's decision.
  /// Only use this after the user had their chance to decide (e.g. after
  /// returning from Settings); it counts as "already asked".
  Future<PermissionResult> refreshStatus(AppPermission permission) async {
    final status = await _service.status(permission);
    await _save(permission, status);
    return status;
  }

  /// Requests [permission] only when it is actually needed:
  /// skipped if already granted, permanently denied, or asked before.
  Future<PermissionResult> requestIfNeeded(AppPermission permission) async {
    final status = await _service.status(permission);
    if (status != PermissionResult.denied) {
      await _save(permission, status);
      return status;
    }
    if (savedDecision(permission) != null) return status;

    final result = await _service.request(permission);
    await _save(permission, result);
    return result;
  }

  /// For a feature that needs [permission] right now (e.g. a video call):
  /// asks whenever the OS still allows it, even if the user said "not now"
  /// before. Stores the result as the user's decision.
  Future<PermissionResult> request(AppPermission permission) async {
    var result = await _service.status(permission);
    if (result == PermissionResult.denied) {
      result = await _service.request(permission);
    }
    await _save(permission, result);
    return result;
  }

  Future<bool> openAppSettings() => _service.openSettings();

  Future<void> _save(AppPermission permission, PermissionResult result) =>
      _prefs.setString(_decisionKey(permission), result.name);
}
