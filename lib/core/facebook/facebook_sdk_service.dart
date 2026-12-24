import 'dart:io' show Platform;

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/remote_app_config_service.dart';
import '../crash/crash_reporter.dart';
import 'facebook_events.dart';

/// Fetches Partner App Facebook credentials (`facebook_app_id` and
/// `facebook_client_token`) from Partner App Firebase Remote Config and hands
/// them to Android `MainActivity`, which initializes the native Facebook SDK.
///
/// Supports both `app_config` JSON (`{"facebook_app_id": ...,
/// "facebook_client_token": ...}`) and direct top-level Remote Config keys
/// (`facebook_app_id`, `facebook_client_token`).
/// Never throws: any failure leaves the SDK uninitialized and the app running.
class FacebookSdkService {
  FacebookSdkService._();

  static const MethodChannel _channel = FacebookEvents.channel;
  static const String appConfigKey = 'app_config';
  static const String appIdKey = 'facebook_app_id';
  static const String clientTokenKey = 'facebook_client_token';

  static final RegExp _appIdPattern = RegExp(r'^\d{8,20}$');
  static final RegExp _tokenPattern = RegExp(r'^[A-Za-z0-9]{16,}$');

  static bool _started = false;

  @visibleForTesting
  static void resetForTest() {
    _started = false;
  }

  /// Extracts & validates credentials from either `app_config` JSON or direct
  /// keys; returns null when missing or invalid.
  @visibleForTesting
  static ({String appId, String clientToken})? parseCredentials({
    String appConfigJson = '',
    String directAppId = '',
    String directClientToken = '',
  }) {
    final snap = RemoteAppConfigSnapshot(
      appConfigRaw: appConfigJson,
      appConfigJson: RemoteAppConfigService.parseAppConfigJson(appConfigJson),
      directStrings: {
        if (directAppId.trim().isNotEmpty) appIdKey: directAppId.trim(),
        if (directClientToken.trim().isNotEmpty)
          clientTokenKey: directClientToken.trim(),
      },
    );
    return _validate(
      appId: snap.readString(appIdKey),
      clientToken: snap.readString(clientTokenKey),
    );
  }

  static ({String appId, String clientToken})? _validate({
    required String appId,
    required String clientToken,
  }) {
    final id = appId.trim();
    final token = clientToken.trim();
    if (!_appIdPattern.hasMatch(id) || !_tokenPattern.hasMatch(token)) {
      return null;
    }
    return (appId: id, clientToken: token);
  }

  /// Call once, AFTER Firebase has been initialized.
  static Future<void> init({
    FirebaseRemoteConfig? remoteConfig,
    bool? isAndroidOverride,
    FacebookEvents? events,
    Future<bool?> Function(String appId, String clientToken)?
    nativeInitializer,
  }) async {
    final targetEvents = events ?? FacebookEvents.instance;
    final isAndroid = isAndroidOverride ?? Platform.isAndroid;
    if (_started || !isAndroid) return;
    _started = true;

    try {
      final snap = await RemoteAppConfigService.fetch(
        remoteConfig: remoteConfig,
      );
      final creds = _validate(
        appId: snap.readString(appIdKey),
        clientToken: snap.readString(clientTokenKey),
      );
      if (creds == null) {
        debugPrint(
          'Facebook: Remote Config values missing/invalid; SDK not started.',
        );
        targetEvents.onSdkUnavailable();
        return;
      }

      final ok = nativeInitializer != null
          ? await nativeInitializer(creds.appId, creds.clientToken)
          : await _channel.invokeMethod<bool>('initialize', {
              'appId': creds.appId,
              'clientToken': creds.clientToken,
            });
      debugPrint('Facebook: SDK initialized=$ok');
      if (ok == true) {
        await targetEvents.onSdkReady();
      } else {
        targetEvents.onSdkUnavailable();
      }
    } catch (e, s) {
      debugPrint('Facebook: init failed: $e');
      CrashReporter.instance.recordNonFatal(
        e,
        s,
        reason: 'facebook_sdk_init',
      );
      targetEvents.onSdkUnavailable();
    }
  }
}
