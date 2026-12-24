import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../analytics/analytics_service.dart';
import '../widgets/force_update_dialog.dart';

/// Parsed value of the `force_update` section inside the `app_config` JSON
/// parameter in Firebase Remote Config.
class ForceUpdateConfig {
  const ForceUpdateConfig({
    this.enabled = false,
    this.forceUpdate = true,
    this.minVersion = '',
    this.latestVersion = '',
    this.title = 'Update Available',
    this.message =
        'A new version of Crush Call is available with exciting improvements '
        'and bug fixes. Please update to continue.',
    this.buttonText = 'Update Now',
    this.laterButtonText = 'Later',
    this.androidStoreUrl = '',
    this.iosStoreUrl = '',
  });

  final bool enabled;
  final bool forceUpdate;
  final String minVersion;
  final String latestVersion;
  final String title;
  final String message;
  final String buttonText;
  final String laterButtonText;
  final String androidStoreUrl;
  final String iosStoreUrl;

  String storeUrlForPlatform(String packageName) {
    if (!kIsWeb && Platform.isIOS) {
      return iosStoreUrl.trim();
    }
    final android = androidStoreUrl.trim();
    if (android.isNotEmpty) return android;
    if (packageName.isNotEmpty) {
      return 'https://play.google.com/store/apps/details?id=$packageName';
    }
    return '';
  }

  static ForceUpdateConfig? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) return null;
      final section = decoded['force_update'];
      if (section is! Map) return null;
      String str(String key, String fallback) {
        final v = section[key];
        if (v is String && v.trim().isNotEmpty) return v.trim();
        return fallback;
      }

      return ForceUpdateConfig(
        enabled: section['enabled'] == true,
        forceUpdate: section['force_update'] is bool
            ? section['force_update'] as bool
            : true,
        minVersion: str('min_version', ''),
        latestVersion: str('latest_version', ''),
        title: str('title', 'Update Available'),
        message: str(
          'message',
          'A new version of Crush Call is available with exciting improvements '
              'and bug fixes. Please update to continue.',
        ),
        buttonText: str('button_text', 'Update Now'),
        laterButtonText: str('later_button_text', 'Later'),
        androidStoreUrl: str('android_store_url', ''),
        iosStoreUrl: str('ios_store_url', ''),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[force-update] invalid JSON config: $e');
      }
      return null;
    }
  }
}

class ForceUpdateDecision {
  const ForceUpdateDecision({
    required this.config,
    required this.currentVersion,
    required this.targetVersion,
    required this.isForced,
    required this.storeUrl,
  });

  final ForceUpdateConfig config;
  final String currentVersion;
  final String targetVersion;
  final bool isForced;
  final String storeUrl;
}

/// Checks Firebase Remote Config (`app_config.force_update`) against the
/// installed app version and displays the theme-matched update dialog when
/// needed.
///
/// Safe by design: never throws, skips silently in tests or when Remote Config
/// is disabled/unavailable, and never overwrites Facebook Remote Config defaults.
class ForceUpdateService {
  ForceUpdateService._();

  static final ForceUpdateService instance = ForceUpdateService._();

  static const String configKey = 'app_config';
  static const MethodChannel _appChannel = MethodChannel(
    'com.crushcall.realvideo/app',
  );

  bool _dialogOpen = false;
  bool _optionalDismissedThisSession = false;

  /// Compares semantic versions (`1.0.5` vs `1.0.10`). Ignores build suffix
  /// after `+` and any leading `v`. Returns `true` when [current] < [target].
  @visibleForTesting
  static bool isVersionLower(String current, String target) {
    final curParts = _parseVersionParts(current);
    final tgtParts = _parseVersionParts(target);
    if (curParts.isEmpty || tgtParts.isEmpty) return false;
    final len = curParts.length > tgtParts.length
        ? curParts.length
        : tgtParts.length;
    for (var i = 0; i < len; i++) {
      final c = i < curParts.length ? curParts[i] : 0;
      final t = i < tgtParts.length ? tgtParts[i] : 0;
      if (c != t) return c < t;
    }
    return false;
  }

  static List<int> _parseVersionParts(String version) {
    var clean = version.trim().toLowerCase();
    if (clean.startsWith('v')) clean = clean.substring(1);
    final plusIndex = clean.indexOf('+');
    if (plusIndex != -1) clean = clean.substring(0, plusIndex);
    final dashIndex = clean.indexOf('-');
    if (dashIndex != -1) clean = clean.substring(0, dashIndex);
    if (clean.isEmpty) return const [];
    final segments = clean.split('.');
    final out = <int>[];
    for (final s in segments) {
      final parsed = int.tryParse(s.trim());
      if (parsed == null) return const [];
      out.add(parsed);
    }
    return out;
  }

  /// Evaluates a parsed config against [currentVersion].
  @visibleForTesting
  static ForceUpdateDecision? evaluate({
    required ForceUpdateConfig config,
    required String currentVersion,
    required String packageName,
  }) {
    if (!config.enabled) return null;
    final mustForce =
        config.forceUpdate &&
        config.minVersion.isNotEmpty &&
        isVersionLower(currentVersion, config.minVersion);
    if (mustForce) {
      return ForceUpdateDecision(
        config: config,
        currentVersion: currentVersion,
        targetVersion: config.minVersion,
        isForced: true,
        storeUrl: config.storeUrlForPlatform(packageName),
      );
    }
    final latestTarget = config.latestVersion.isNotEmpty
        ? config.latestVersion
        : config.minVersion;
    if (!config.forceUpdate &&
        latestTarget.isNotEmpty &&
        isVersionLower(currentVersion, latestTarget)) {
      return ForceUpdateDecision(
        config: config,
        currentVersion: currentVersion,
        targetVersion: latestTarget,
        isForced: false,
        storeUrl: config.storeUrlForPlatform(packageName),
      );
    }
    return null;
  }

  Future<ForceUpdateDecision?> check({bool fetch = true}) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return null;
    try {
      final rc = FirebaseRemoteConfig.instance;
      if (fetch) {
        await rc.setConfigSettings(
          RemoteConfigSettings(
            fetchTimeout: const Duration(seconds: 10),
            minimumFetchInterval: kDebugMode
                ? Duration.zero
                : const Duration(hours: 1),
          ),
        );
        try {
          await rc.fetchAndActivate();
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[force-update] Remote Config fetch failed: $e');
          }
        }
      }
      final raw = rc.getString(configKey);
      final config = ForceUpdateConfig.tryParse(raw);
      if (config == null || !config.enabled) return null;
      final info = await PackageInfo.fromPlatform();
      final decision = evaluate(
        config: config,
        currentVersion: info.version,
        packageName: info.packageName,
      );
      if (kDebugMode) {
        debugPrint(
          '[force-update] current=${info.version} min=${config.minVersion} '
          'latest=${config.latestVersion} force=${config.forceUpdate} '
          'show=${decision != null}',
        );
      }
      return decision;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[force-update] check failed: $e');
      }
      return null;
    }
  }

  /// Checks Remote Config and shows the update dialog if required.
  /// Returns `true` when a mandatory (force) update is blocking the app.
  Future<bool> checkAndShow(
    BuildContext context, {
    bool fetch = true,
  }) async {
    if (_dialogOpen || !context.mounted) return false;
    final decision = await check(fetch: fetch);
    if (decision == null || _dialogOpen || !context.mounted) {
      return false;
    }
    if (!decision.isForced && _optionalDismissedThisSession) {
      return false;
    }

    _dialogOpen = true;
    AnalyticsService.instance.logEvent('force_update_shown', {
      'is_forced': decision.isForced,
      'current_version': decision.currentVersion,
      'target_version': decision.targetVersion,
    });
    try {
      final dismissedOptional = await showForceUpdateDialog(
        context,
        decision: decision,
        onUpdatePressed: () async {
          AnalyticsService.instance.buttonTap(
            'force_update_now',
            extra: {'is_forced': decision.isForced},
          );
          return openStoreUrl(decision.storeUrl);
        },
        onLaterPressed: () {
          AnalyticsService.instance.buttonTap('force_update_later');
        },
      );
      if (!decision.isForced && dismissedOptional) {
        _optionalDismissedThisSession = true;
      }
    } finally {
      _dialogOpen = false;
    }
    return decision.isForced;
  }

  /// Opens the Play Store / App Store URL via native platform intent.
  Future<bool> openStoreUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    try {
      final opened = await _appChannel.invokeMethod<bool>('openUrl', {
        'url': trimmed,
      });
      return opened == true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[force-update] openStoreUrl failed: $e');
      }
      return false;
    }
  }
}
