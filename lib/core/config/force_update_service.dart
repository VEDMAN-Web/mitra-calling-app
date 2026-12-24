import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'remote_app_config_service.dart';

/// Parsed installed version details (`versionName` and `buildNumber`).
class AppVersionInfo {
  const AppVersionInfo({required this.versionName, this.buildNumber});

  final String versionName;
  final int? buildNumber;
}

/// Returned when [ForceUpdateService.checkOnce] determines the installed app
/// is older than the configured minimum supported version.
class ForceUpdateRequirement {
  const ForceUpdateRequirement({
    required this.installedVersion,
    required this.minVersion,
    required this.latestVersion,
    required this.title,
    required this.message,
    required this.playStoreUrl,
    this.installedBuildNumber,
    this.minBuildNumber,
  });

  final String installedVersion;
  final String minVersion;
  final String latestVersion;
  final String title;
  final String message;
  final String playStoreUrl;
  final int? installedBuildNumber;
  final int? minBuildNumber;
}

/// Checks whether the installed Partner App version meets the minimum supported
/// version configured in Firebase Remote Config (`app_config` -> `force_update`,
/// or flat `min_supported_version` / `latest_version` / `play_store_url` keys).
///
/// * Executes only once per app run via [checkOnce].
/// * Fails open (returns `null`) if Remote Config or native version lookup fails,
///   so transient outages never block partners.
class ForceUpdateService {
  ForceUpdateService._();

  static const MethodChannel channel = MethodChannel('com.crushcall.partner/app');
  static const String defaultPlayStoreUrl =
      'https://play.google.com/store/apps/details?id=com.crushcall.partner.com';
  static const String defaultTitle = 'Update Required';
  static const String defaultMessage =
      'A new version is required to continue using the app.';

  static bool _checked = false;
  static ForceUpdateRequirement? _cachedResult;

  @visibleForTesting
  static void resetForTest() {
    _checked = false;
    _cachedResult = null;
  }

  /// Checks once per app launch and caches the result so screen navigation
  /// never triggers duplicate checks.
  static Future<ForceUpdateRequirement?> checkOnce({
    Future<RemoteAppConfigSnapshot> Function()? configLoader,
    Future<AppVersionInfo?> Function()? versionLoader,
  }) async {
    if (_checked) return _cachedResult;
    _checked = true;

    try {
      final config = await (configLoader?.call() ?? RemoteAppConfigService.fetch());
      final installed = await (versionLoader?.call() ?? _loadInstalledVersion());
      if (installed == null) return null;

      _cachedResult = evaluate(config: config, installed: installed);
      return _cachedResult;
    } catch (e) {
      debugPrint('ForceUpdate: check failed (failing open): $e');
      return null;
    }
  }

  /// Pure evaluation helper (unit-testable with any config & version).
  @visibleForTesting
  static ForceUpdateRequirement? evaluate({
    required RemoteAppConfigSnapshot config,
    required AppVersionInfo installed,
  }) {
    final forceFlag = _parseBool(
      config.readValue('force', nestedSection: 'force_update'),
    );
    if (forceFlag == false) return null;

    var minVersion = config.readString(
      'min_version',
      nestedSection: 'force_update',
    );
    if (minVersion.isEmpty) {
      minVersion = config.readString(
        'min_supported_version',
        nestedSection: 'force_update',
      );
    }
    if (minVersion.isEmpty) return null;

    final minBuild = _parseInt(
      config.readValue('min_build_number', nestedSection: 'force_update'),
    );

    if (!isUpdateRequired(
      installedVersion: installed.versionName,
      minSupportedVersion: minVersion,
      installedBuildNumber: installed.buildNumber,
      minBuildNumber: minBuild,
    )) {
      return null;
    }

    final latest = config.readString(
      'latest_version',
      nestedSection: 'force_update',
    );
    var title = config.readString('title', nestedSection: 'force_update');
    if (title.isEmpty) {
      title = config.readString('force_update_title');
    }
    var message = config.readString('message', nestedSection: 'force_update');
    if (message.isEmpty) {
      message = config.readString('force_update_message');
    }
    var storeUrl = config.readString(
      'play_store_url',
      nestedSection: 'force_update',
    );
    if (storeUrl.isEmpty) {
      storeUrl = config.readString('store_url', nestedSection: 'force_update');
    }
    final validStoreUrl = _sanitizeStoreUrl(storeUrl) ?? defaultPlayStoreUrl;

    return ForceUpdateRequirement(
      installedVersion: installed.versionName.trim(),
      minVersion: minVersion,
      latestVersion: latest.isEmpty ? minVersion : latest,
      title: title.isEmpty ? defaultTitle : title,
      message: message.isEmpty ? defaultMessage : message,
      playStoreUrl: validStoreUrl,
      installedBuildNumber: installed.buildNumber,
      minBuildNumber: minBuild,
    );
  }

  /// Returns `true` when [installedVersion] (plus optional build number when
  /// versions match) is strictly lower than [minSupportedVersion].
  @visibleForTesting
  static bool isUpdateRequired({
    required String installedVersion,
    required String minSupportedVersion,
    int? installedBuildNumber,
    int? minBuildNumber,
  }) {
    final current = _parseVersionParts(installedVersion);
    final minimum = _parseVersionParts(minSupportedVersion);
    if (current == null || minimum == null) return false;

    final cmp = _compareLists(current, minimum);
    if (cmp < 0) return true;
    if (cmp > 0) return false;

    if (minBuildNumber != null &&
        installedBuildNumber != null &&
        installedBuildNumber < minBuildNumber) {
      return true;
    }
    return false;
  }

  /// Launches the configurable Partner App Play Store listing natively.
  static Future<bool> openStore(
    String url, {
    Future<bool?> Function(String url)? urlLauncher,
  }) async {
    final target = _sanitizeStoreUrl(url) ?? defaultPlayStoreUrl;
    try {
      final ok = urlLauncher != null
          ? await urlLauncher(target)
          : await channel.invokeMethod<bool>('openUrl', {'url': target});
      return ok == true;
    } catch (e) {
      debugPrint('ForceUpdate: openStore failed: $e');
      return false;
    }
  }

  static Future<AppVersionInfo?> _loadInstalledVersion() async {
    try {
      final res = await channel.invokeMapMethod<String, dynamic>(
        'getAppVersion',
      );
      if (res == null) return null;
      final versionName = '${res['versionName'] ?? ''}'.trim();
      if (versionName.isEmpty) return null;
      final buildRaw = res['buildNumber'];
      final buildNumber = buildRaw is int
          ? buildRaw
          : int.tryParse('$buildRaw');
      return AppVersionInfo(
        versionName: versionName,
        buildNumber: buildNumber,
      );
    } on MissingPluginException {
      // Running in unit/widget tests or unsupported desktop platform.
      return null;
    } catch (e) {
      debugPrint('ForceUpdate: getAppVersion failed: $e');
      return null;
    }
  }

  static List<int>? _parseVersionParts(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return null;
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1).trim();
    }
    final plusIndex = cleaned.indexOf('+');
    if (plusIndex != -1) cleaned = cleaned.substring(0, plusIndex);
    final dashIndex = cleaned.indexOf('-');
    if (dashIndex != -1) cleaned = cleaned.substring(0, dashIndex);
    if (cleaned.isEmpty) return null;

    final segments = cleaned.split('.');
    final out = <int>[];
    for (final s in segments) {
      final parsed = int.tryParse(s.trim());
      if (parsed == null || parsed < 0) return null;
      out.add(parsed);
    }
    return out;
  }

  static int _compareLists(List<int> a, List<int> b) {
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av.compareTo(bv);
    }
    return 0;
  }

  static bool? _parseBool(Object? raw) {
    if (raw is bool) return raw;
    if (raw is String) {
      final lower = raw.trim().toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    if (raw is num) return raw != 0;
    return null;
  }

  static int? _parseInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  static String? _sanitizeStoreUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return null;
    if (uri.scheme == 'https' || uri.scheme == 'http' || uri.scheme == 'market') {
      return trimmed;
    }
    return null;
  }
}
