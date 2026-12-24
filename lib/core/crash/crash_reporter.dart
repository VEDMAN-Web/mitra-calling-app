import 'dart:isolate';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../analytics/analytics_service.dart';

/// Single entry point for Firebase Crashlytics.
///
/// * Collection is on in release/profile builds and off in debug builds,
///   unless run with `--dart-define=CRASHLYTICS_IN_DEBUG=true`.
/// * Global handlers are always installed (so errors still print in debug),
///   but only reach Crashlytics when it is enabled.
/// * Nothing is swallowed: every handler keeps the original stack trace and
///   still prints through Flutter's normal error output.
/// * Messages are redacted for tokens, emails and long digit runs before
///   they leave the device. Never pass personal data on purpose.
class CrashReporter {
  CrashReporter._();

  static final CrashReporter instance = CrashReporter._();

  static const bool _enabledInDebug = bool.fromEnvironment(
    'CRASHLYTICS_IN_DEBUG',
  );

  /// Set with `--dart-define=CRASHLYTICS_TEST_CRASH=true` to send a test
  /// non-fatal error and a test crash shortly after launch. Off by default,
  /// and compiled out of normal builds.
  static const bool testCrashRequested = bool.fromEnvironment(
    'CRASHLYTICS_TEST_CRASH',
  );

  FirebaseCrashlytics? _crashlytics;
  bool _handlersInstalled = false;
  bool get isEnabled => _crashlytics != null;

  @visibleForTesting
  void Function(Object error, StackTrace stack, {required bool fatal, String? reason})?
  errorObserver;

  static String get environment => kReleaseMode
      ? 'production'
      : kProfileMode
      ? 'profile'
      : 'debug';

  /// Initialises Crashlytics on the already-initialised Firebase app and
  /// installs the global error handlers. Call once, first thing in `main`.
  Future<void> init() async {
    // Firebase is initialised once, in AnalyticsService; this reuses it.
    await AnalyticsService.ensureFirebaseInitialized();
    _installHandlers();
    if (Firebase.apps.isEmpty) return;
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      final collect = !kDebugMode || _enabledInDebug;
      await crashlytics.setCrashlyticsCollectionEnabled(collect);
      _crashlytics = crashlytics;
      await Future.wait([
        crashlytics.setCustomKey('environment', environment),
        crashlytics.setCustomKey('app_type', 'partner'),
        crashlytics.setCustomKey('user_type', 'partner'),
        crashlytics.setCustomKey('screen', 'launch'),
      ]);
    } catch (e, s) {
      debugPrint('Crashlytics disabled: $e\n$s');
    }
  }

  void _installHandlers() {
    // Flutter framework errors (build, layout, paint, gestures…).
    FlutterError.onError = (details) {
      FlutterError.presentError(details); // keep the normal console output
      final c = _crashlytics;
      if (c == null) return;
      c.recordFlutterFatalError(details).catchError(_reportFailure);
    };

    // Uncaught async errors and platform-level errors.
    PlatformDispatcher.instance.onError = (error, stack) {
      handleZoneError(error, stack);
      return true;
    };

    if (_handlersInstalled) return;
    _handlersInstalled = true;

    // Errors that escape any isolate-level handler.
    Isolate.current.addErrorListener(
      RawReceivePort((dynamic pair) {
        final list = pair as List<dynamic>;
        final stack = list.last == null
            ? StackTrace.empty
            : StackTrace.fromString(list.last.toString());
        handleZoneError(list.first as Object, stack);
      }).sendPort,
    );
  }

  /// Handler for `runZonedGuarded` and uncaught async errors: fatal.
  void handleZoneError(Object error, StackTrace stack) {
    debugPrint('Uncaught error: $error\n$stack');
    _record(error, stack, fatal: true, reason: 'uncaught');
  }

  /// Reports a handled-but-unexpected error without crashing the app.
  void recordNonFatal(Object error, StackTrace stack, {String? reason}) =>
      _record(error, stack, fatal: false, reason: reason);

  /// A short breadcrumb attached to the next crash report.
  void log(String message) {
    final c = _crashlytics;
    if (c == null) return;
    try {
      c.log(redact(message)).catchError(_reportFailure);
    } catch (e) {
      debugPrint('Crashlytics log failed: $e');
    }
  }

  void setScreen(String screen) => setKey('screen', screen);

  /// Attaches a custom key-value pair (string values are PII-redacted).
  void setKey(String key, Object value) {
    final c = _crashlytics;
    if (c == null) return;
    try {
      final safeValue = value is String ? redact(value) : value;
      c.setCustomKey(key, safeValue).catchError(_reportFailure);
    } catch (e) {
      debugPrint('Crashlytics key failed: $e');
    }
  }

  /// Associates anonymized internal Partner ID with crash reports; pass
  /// null/empty on logout or account deletion to clear.
  void setUserId(String? id) {
    final c = _crashlytics;
    if (c == null) return;
    try {
      final clean = (id == null || id.trim().isEmpty) ? '' : redact(id.trim());
      c.setUserIdentifier(clean).catchError(_reportFailure);
    } catch (e) {
      debugPrint('Crashlytics setUserId failed: $e');
    }
  }

  void _record(
    Object error,
    StackTrace stack, {
    required bool fatal,
    String? reason,
  }) {
    final text = error.toString();
    final safe = redact(text);
    final sanitizedError =
        safe == text ? error : _RedactedError(error.runtimeType, safe);
    errorObserver?.call(sanitizedError, stack, fatal: fatal, reason: reason);
    final c = _crashlytics;
    if (c == null) return;
    try {
      c
          .recordError(
            // Keep the original object (type + grouping) unless it carried
            // something sensitive.
            sanitizedError,
            stack,
            reason: reason,
            fatal: fatal,
          )
          .catchError(_reportFailure);
    } catch (e) {
      debugPrint('Crashlytics record failed: $e');
    }
  }

  static void _reportFailure(Object e) =>
      debugPrint('Crashlytics call failed: $e');

  // ── Redaction ────────────────────────────────────────────────────────

  static final List<(RegExp, String)> _patterns = [
    (
      RegExp(r'Bearer\s+[A-Za-z0-9\-._~+/]+=*', caseSensitive: false),
      'Bearer [token]',
    ),
    (RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*'), '[jwt]'),
    (RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+'), '[email]'),
    (
      RegExp(
        r'(token|authorization|password|otp)["\x27]?\s*[:=]\s*["\x27]?[^\s"\x27,}&]+',
        caseSensitive: false,
      ),
      r'$1=[redacted]',
    ),
    (RegExp(r'\+?\d[\d\s-]{7,}\d'), '[number]'),
  ];

  @visibleForTesting
  static String redact(String input) {
    var out = input;
    for (final (pattern, replacement) in _patterns) {
      out = out.replaceAllMapped(pattern, (m) {
        // Support the `$1` back-reference used above.
        return replacement.replaceAll(
          r'$1',
          m.groupCount >= 1 ? (m[1] ?? '') : '',
        );
      });
    }
    return out;
  }

  // ── Verification ─────────────────────────────────────────────────────

  /// Sends a test non-fatal error, then a real native crash. Only reachable
  /// in non-release builds with `--dart-define=CRASHLYTICS_TEST_CRASH=true`.
  Future<void> runTestCrash() async {
    if (kReleaseMode || !testCrashRequested) return;
    final c = _crashlytics;
    if (c == null) {
      debugPrint(
        'Test crash skipped: Crashlytics is disabled in this build '
        '(add --dart-define=CRASHLYTICS_IN_DEBUG=true).',
      );
      return;
    }
    log('Controlled Crashlytics test started');
    try {
      throw StateError('Crashlytics test non-fatal error');
    } catch (e, s) {
      recordNonFatal(e, s, reason: 'controlled_test');
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    c.crash(); // Fatal native crash; reported on the next launch.
  }
}

/// An error whose message had sensitive text removed; keeps the original type
/// name so reports still group sensibly.
class _RedactedError implements Exception {
  _RedactedError(this.type, this.message);
  final Type type;
  final String message;
  @override
  String toString() => '$type: $message';
}
