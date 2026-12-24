import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Immutable snapshot of Partner App Firebase Remote Config values.
class RemoteAppConfigSnapshot {
  const RemoteAppConfigSnapshot({
    this.appConfigRaw = '',
    this.appConfigJson = const {},
    this.directStrings = const {},
  });

  final String appConfigRaw;
  final Map<String, dynamic> appConfigJson;
  final Map<String, String> directStrings;

  String readString(String key, {String? nestedSection}) {
    if (nestedSection != null) {
      final section = appConfigJson[nestedSection];
      if (section is Map && section[key] != null) {
        return '${section[key]}'.trim();
      }
    }
    if (appConfigJson[key] != null) {
      return '${appConfigJson[key]}'.trim();
    }
    return (directStrings[key] ?? '').trim();
  }

  Object? readValue(String key, {String? nestedSection}) {
    if (nestedSection != null) {
      final section = appConfigJson[nestedSection];
      if (section is Map && section.containsKey(key)) {
        return section[key];
      }
    }
    if (appConfigJson.containsKey(key)) {
      return appConfigJson[key];
    }
    return directStrings[key];
  }
}

/// Fetches and caches Partner App configuration from Firebase Remote Config once
/// per app session, shared by both [FacebookSdkService] and [ForceUpdateService].
class RemoteAppConfigService {
  RemoteAppConfigService._();

  static const String appConfigKey = 'app_config';

  static const List<String> directFallbackKeys = [
    'facebook_app_id',
    'facebook_client_token',
    'force_update',
    'min_supported_version',
    'min_version',
    'latest_version',
    'min_build_number',
    'play_store_url',
    'store_url',
    'force_update_title',
    'force_update_message',
  ];

  static Future<RemoteAppConfigSnapshot>? _inFlight;
  static RemoteAppConfigSnapshot? _cached;

  @visibleForTesting
  static RemoteAppConfigSnapshot? overrideSnapshot;

  @visibleForTesting
  static void resetForTest() {
    _inFlight = null;
    _cached = null;
    overrideSnapshot = null;
  }

  /// Fetches Remote Config once and reuses the activated snapshot thereafter.
  /// Never throws; returns an empty snapshot when Firebase is unavailable.
  static Future<RemoteAppConfigSnapshot> fetch({
    FirebaseRemoteConfig? remoteConfig,
  }) {
    if (overrideSnapshot != null) return Future.value(overrideSnapshot!);
    if (remoteConfig == null && _cached != null) return Future.value(_cached!);
    if (remoteConfig == null && _inFlight != null) return _inFlight!;

    final future = _load(remoteConfig: remoteConfig);
    if (remoteConfig == null) {
      _inFlight = future.then((snap) {
        _cached = snap;
        return snap;
      });
      return _inFlight!;
    }
    return future;
  }

  static Future<RemoteAppConfigSnapshot> _load({
    FirebaseRemoteConfig? remoteConfig,
  }) async {
    try {
      if (remoteConfig == null && Firebase.apps.isEmpty) {
        return const RemoteAppConfigSnapshot();
      }
      final rc = remoteConfig ?? FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval:
              kDebugMode ? Duration.zero : const Duration(hours: 1),
        ),
      );
      await rc.setDefaults({
        appConfigKey: '',
        for (final k in directFallbackKeys) k: '',
      });
      try {
        await rc.fetchAndActivate();
      } catch (e) {
        debugPrint('RemoteAppConfig: fetch failed: $e');
      }
      return snapshotFromRemoteConfig(rc);
    } catch (e) {
      debugPrint('RemoteAppConfig: load failed: $e');
      return const RemoteAppConfigSnapshot();
    }
  }

  /// Decodes raw `app_config` JSON safely into a map.
  static Map<String, dynamic> parseAppConfigJson(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const {};
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry('$k', v));
      }
    } catch (e) {
      debugPrint('RemoteAppConfig: invalid app_config JSON: $e');
    }
    return const {};
  }

  @visibleForTesting
  static RemoteAppConfigSnapshot snapshotFromRemoteConfig(
    FirebaseRemoteConfig rc,
  ) {
    final raw = rc.getString(appConfigKey).trim();
    final jsonMap = parseAppConfigJson(raw);
    final direct = <String, String>{};
    for (final k in directFallbackKeys) {
      final v = rc.getString(k).trim();
      if (v.isNotEmpty) direct[k] = v;
    }
    return RemoteAppConfigSnapshot(
      appConfigRaw: raw,
      appConfigJson: jsonMap,
      directStrings: direct,
    );
  }
}
