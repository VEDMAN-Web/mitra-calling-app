import 'dart:async';
import 'dart:isolate';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The one place the app talks to Firebase Crashlytics.
///
/// * Collection is ON in release / profile builds and OFF in debug builds,
///   unless the app is run with `--dart-define=CRASHLYTICS_IN_DEBUG=true`
///   (used to verify the integration).
/// * Every method is safe to call at any time (before Firebase is ready it
///   does nothing) and never throws.
/// * Only pass non-sensitive text: never passwords, OTPs, tokens, e-mail,
///   phone numbers or chat messages. Log event / screen names only.
class CrashReporter {
  CrashReporter._();

  static const bool _inDebug = bool.fromEnvironment('CRASHLYTICS_IN_DEBUG');

  /// Run the controlled test crash (debug / testing builds only):
  /// `--dart-define=CRASHLYTICS_TEST_CRASH=true`.
  static const bool _testCrash = bool.fromEnvironment('CRASHLYTICS_TEST_CRASH');

  static bool _ready = false;
  static bool get isReady => _ready;

  /// Call once, AFTER `Firebase.initializeApp`. Installs the global handlers.
  static Future<void> init() async {
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      await crashlytics.setCrashlyticsCollectionEnabled(
        !kDebugMode || _inDebug,
      );
      _ready = true;

      // Uncaught Flutter framework errors (build / layout / gesture ...).
      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        // Keep the normal console output in debug.
        if (previous != null) previous(details);
        crashlytics.recordFlutterFatalError(details);
      };

      // Unhandled async errors and platform-level errors.
      PlatformDispatcher.instance.onError = (error, stack) {
        crashlytics.recordError(error, stack, fatal: true);
        return true;
      };

      // Errors thrown in other isolates.
      Isolate.current.addErrorListener(
        RawReceivePort((dynamic pair) async {
          final list = pair as List<dynamic>;
          await crashlytics.recordError(
            list.first,
            StackTrace.fromString(list.last.toString()),
            fatal: true,
          );
        }).sendPort,
      );

      await _setStaticKeys();
    } catch (e, s) {
      _ready = false;
      debugPrint('Crashlytics init failed: $e\n$s');
    }
  }

  static Future<void> _setStaticKeys() async {
    final c = FirebaseCrashlytics.instance;
    await c.setCustomKey(
      'environment',
      kReleaseMode ? 'production' : (kProfileMode ? 'profile' : 'debug'),
    );
    try {
      final info = await PackageInfo.fromPlatform();
      await c.setCustomKey('app_version', info.version);
      await c.setCustomKey('build_number', info.buildNumber);
    } catch (e) {
      // Version keys are a nice-to-have; the other keys are already set.
      debugPrint('Crashlytics version keys not set: $e');
    }
  }

  /// Errors caught by the `runZonedGuarded` safety net in `main`.
  static void recordZoneError(Object error, StackTrace stack) {
    if (_ready) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    } else {
      debugPrint('Uncaught zone error: $error\n$stack');
    }
  }

  /// A handled-but-unexpected error: reported as non-fatal, with its stack.
  static void recordError(Object error, StackTrace? stack, {String? reason}) {
    if (!_ready) return;
    try {
      FirebaseCrashlytics.instance.recordError(
        error,
        stack ?? StackTrace.current,
        reason: reason,
        fatal: false,
      );
    } catch (e) {
      debugPrint('Crashlytics recordError failed: $e');
    }
  }

  /// Breadcrumb attached to the next crash report.
  static void log(String message) {
    if (!_ready) return;
    try {
      unawaited(FirebaseCrashlytics.instance.log(message));
    } catch (e) {
      debugPrint('Crashlytics log failed: $e');
    }
  }

  static void setKey(String key, Object value) {
    if (!_ready) return;
    try {
      unawaited(FirebaseCrashlytics.instance.setCustomKey(key, value));
    } catch (e) {
      debugPrint('Crashlytics setKey failed: $e');
    }
  }

  /// Internal user id only (never e-mail / phone). Null clears it.
  static void setUserId(String? id) {
    if (!_ready) return;
    try {
      unawaited(FirebaseCrashlytics.instance.setUserIdentifier(id ?? ''));
    } catch (e) {
      debugPrint('Crashlytics setUserId failed: $e');
    }
  }

  /// Controlled test crash. Does nothing in release builds, and only runs
  /// when started with `--dart-define=CRASHLYTICS_TEST_CRASH=true`.
  static void runTestCrashIfRequested() {
    if (kReleaseMode || !_testCrash || !_ready) return;
    log('controlled test crash requested');
    recordError(
      StateError('Crashlytics controlled NON-FATAL test'),
      StackTrace.current,
      reason: 'test',
    );
    // Fatal: the app dies and the report uploads on the next launch.
    Future<void>.delayed(const Duration(seconds: 3), () {
      FirebaseCrashlytics.instance.crash();
    });
  }
}
