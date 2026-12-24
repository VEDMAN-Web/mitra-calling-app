import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'facebook_events.dart';

/// Fetches the Facebook App ID / Client Token from Firebase Remote Config and
/// hands them to the Android layer, which initializes the Facebook SDK.
///
/// Never throws: any failure leaves the SDK uninitialized and the app running.
class FacebookSdkService {
  FacebookSdkService._();

  static const _channel = MethodChannel('com.crushcall.realvideo/facebook');
  static const appConfigKey = 'app_config';
  static const appIdKey = 'facebook_app_id';
  static const clientTokenKey = 'facebook_client_token';

  static bool _started = false;

  /// Call once, AFTER `Firebase.initializeApp`.
  static Future<void> init() async {
    if (_started || !Platform.isAndroid) return;
    _started = true;
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval:
              kDebugMode ? Duration.zero : const Duration(hours: 1),
        ),
      );
      // Empty default: if the fetch fails we simply skip initialization.
      await rc.setDefaults(const {appConfigKey: ''});
      try {
        await rc.fetchAndActivate();
      } catch (e) {
        // Fall back to previously activated / default values.
        debugPrint('Facebook: Remote Config fetch failed: $e');
      }

      final raw = rc.getString(appConfigKey).trim();
      Map<dynamic, dynamic>? json;
      if (raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) json = decoded;
        } catch (e) {
          debugPrint('Facebook: invalid app_config JSON: $e');
        }
      }
      final appId = '${json?[appIdKey] ?? ''}'.trim();
      final clientToken = '${json?[clientTokenKey] ?? ''}'.trim();
      // Facebook App IDs are numeric; client tokens are alphanumeric. Anything
      // else (empty, a placeholder, stray text) is treated as not configured.
      final valid =
          RegExp(r'^\d{8,20}$').hasMatch(appId) &&
          RegExp(r'^[A-Za-z0-9]{16,}$').hasMatch(clientToken);
      if (!valid) {
        debugPrint('Facebook: Remote Config values missing/invalid; SDK not started.');
        FacebookEvents.instance.onSdkUnavailable();
        return;
      }

      final ok = await _channel.invokeMethod<bool>('initialize', {
        'appId': appId,
        'clientToken': clientToken,
      });
      debugPrint('Facebook: SDK initialized=$ok');
      if (ok == true) {
        await FacebookEvents.instance.onSdkReady();
      } else {
        FacebookEvents.instance.onSdkUnavailable();
      }
    } catch (e) {
      debugPrint('Facebook: init failed: $e');
      FacebookEvents.instance.onSdkUnavailable();
    }
  }
}
