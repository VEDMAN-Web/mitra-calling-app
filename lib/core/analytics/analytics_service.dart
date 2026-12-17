// Firebase is disabled: the code below is commented out.
// import 'dart:async';

// import 'package:firebase_analytics/firebase_analytics.dart';
// import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

// import '../../firebase_options.dart';
import '../crash/crash_reporter.dart';

/// Event names. One place, snake_case, so dashboards stay consistent.
class AnalyticsEvents {
  AnalyticsEvents._();

  static const screenView = 'screen_view'; // Firebase standard
  static const buttonClick = 'button_click';
  static const tabSelected = 'tab_selected';
  static const userAction = 'user_action';
  static const login = 'login'; // Firebase standard
  static const signUp = 'sign_up'; // Firebase standard
  static const logout = 'logout';
  static const loginOtpRequested = 'login_otp_requested';
  static const availabilityToggled = 'availability_toggled';
  static const callReceived = 'call_received';
  static const callStarted = 'call_started';
  static const callConnected = 'call_connected';
  static const callEnded = 'call_ended';
  static const chatMessageSent = 'chat_message_sent';
  static const chatMessageReceived = 'chat_message_received';
  static const favouriteAdded = 'favourite_added';
  static const favouriteRemoved = 'favourite_removed';
}

/// Single entry point for Firebase Analytics.
///
/// * Never throws and never blocks: every call is fire-and-forget and is a
///   no-op until [init] succeeded (so unit/widget tests need no Firebase).
/// * Only sends what it is given after [_sanitize]: values are capped at 100
///   chars and keys that could carry personal data are dropped. Callers must
///   still never pass phone numbers, emails, OTPs, passwords or message text.
class AnalyticsService {
  AnalyticsService._();

  static final AnalyticsService instance = AnalyticsService._();

  // FirebaseAnalytics? _analytics;
  String _currentScreen = 'unknown';

  // bool get isEnabled => _analytics != null;
  bool get isEnabled => false;

  /// Screen the user is on now; attached to taps and actions.
  String get currentScreen => _currentScreen;

  /// Initialises Firebase (reusing the existing [DefaultFirebaseOptions]) and
  /// Analytics. A failure leaves analytics disabled; the app keeps working.
  Future<void> init() async {
    // try {
      // await ensureFirebaseInitialized();
      // final analytics = FirebaseAnalytics.instance;
      // await analytics.setAnalyticsCollectionEnabled(true);
      // await analytics.setUserProperty(name: 'user_type', value: 'partner');
      // _analytics = analytics;
    // } catch (e) {
      // debugPrint('Analytics disabled: $e');
    // }
  }

  // /// Initialises the default Firebase app exactly once. Shared with
  // /// Crashlytics so there is never a second initialisation.
  // static Future<void> ensureFirebaseInitialized() async {
    // try {
      // if (Firebase.apps.isEmpty) {
        // await Firebase.initializeApp(
          // options: DefaultFirebaseOptions.currentPlatform,
        // );
      // }
    // } catch (e, s) {
      // debugPrint('Firebase init failed: $e\n$s');
    // }
  // }

  // ── Generic ──────────────────────────────────────────────────────────

  void logEvent(String name, [Map<String, Object?> params = const {}]) {
    CrashReporter.instance.log('event: $name on $_currentScreen');
    // final analytics = _analytics;
    // if (analytics == null) return;
    // try {
      // final clean = _sanitize({
        // 'screen_name': _currentScreen,
        // 'user_type': 'partner',
        // ...params,
      // });
      // unawaited(
        // analytics
            // .logEvent(name: name, parameters: clean)
            // .catchError((Object e) => debugPrint('Analytics error: $e')),
      // );
    // } catch (e) {
      // debugPrint('Analytics error: $e');
    // }
  }

  // ── Navigation ───────────────────────────────────────────────────────

  void logScreenView(String screenName, {String? screenClass}) {
    _currentScreen = screenName;
    CrashReporter.instance.setScreen(screenName);
    CrashReporter.instance.log('screen: $screenName');
    // final analytics = _analytics;
    // if (analytics == null) return;
    // unawaited(
      // analytics
          // .logScreenView(
            // screenName: screenName,
            // screenClass: screenClass ?? screenName,
          // )
          // .catchError((Object e) => debugPrint('Analytics error: $e')),
    // );
  }

  void logTabSelected(String tabName) {
    logEvent(AnalyticsEvents.tabSelected, {'tab_name': tabName});
    logScreenView('home_$tabName');
  }

  // ── Interactions ─────────────────────────────────────────────────────

  /// A button, icon or menu item was tapped. [name] must be a fixed name
  /// (e.g. a label constant), never user-entered or dynamic text.
  void logButtonClick(String name) =>
      logEvent(AnalyticsEvents.buttonClick, {'button_name': slug(name)});

  void logAction(String action, {Map<String, Object?> params = const {}}) =>
      logEvent(AnalyticsEvents.userAction, {
        'action_type': slug(action),
        ...params,
      });

  // ── Auth ─────────────────────────────────────────────────────────────

  void logLogin() => logEvent(AnalyticsEvents.login, {'method': 'email_otp'});

  void logLogout() {
    logEvent(AnalyticsEvents.logout);
    // final analytics = _analytics;
    // if (analytics != null) {
      // unawaited(analytics.setUserId(id: null).catchError((_) {}));
    // }
  }

  // ── Calls ────────────────────────────────────────────────────────────

  /// [direction] is `incoming` or `outgoing`.
  void logCall(
    String event,
    String direction, {
    int? durationSeconds,
    String? result,
  }) => logEvent(event, {
    'call_direction': direction,
    'call_type': 'video',
    'duration_seconds': ?durationSeconds,
    'result': ?result,
  });

  // ── Chat ─────────────────────────────────────────────────────────────

  /// Only the fact that a message moved, never its content.
  void logChatMessage({required bool sent, String type = 'text'}) => logEvent(
    sent
        ? AnalyticsEvents.chatMessageSent
        : AnalyticsEvents.chatMessageReceived,
    {'message_type': type},
  );

  // ── Favourites ───────────────────────────────────────────────────────

  /// Not wired to a screen: the partner app has no favourites feature yet.
  /// Call this from the future favourite toggle.
  void logFavourite({required bool added, required String itemType}) =>
      logEvent(
        added
            ? AnalyticsEvents.favouriteAdded
            : AnalyticsEvents.favouriteRemoved,
        {'item_type': itemType},
      );

  // ── Helpers ──────────────────────────────────────────────────────────

  /// `"Start registration →"` → `start_registration`.
  static String slug(String value) {
    final s = value
        .trim()
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m[1]}_${m[2]}',
        )
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (s.isEmpty) return 'unknown';
    return s.length > 40 ? s.substring(0, 40) : s;
  }

  static final RegExp _sensitiveKey = RegExp(
    r'phone|mobile|otp|pass(word)?|email|token|message_text|^text$|^body$|name$',
    caseSensitive: false,
  );

  @visibleForTesting
  static Map<String, Object> sanitize(Map<String, Object?> params) =>
      _sanitize(params);

  static Map<String, Object> _sanitize(Map<String, Object?> params) {
    final out = <String, Object>{};
    params.forEach((key, value) {
      if (value == null) return;
      // `screen_name` / `button_name` / `tab_name` are our own fixed names.
      final isOwnName =
          key == 'screen_name' || key == 'button_name' || key == 'tab_name';
      if (!isOwnName && _sensitiveKey.hasMatch(key)) return;
      if (value is num) {
        out[key] = value;
      } else if (value is bool) {
        out[key] = value ? 1 : 0;
      } else {
        final s = value.toString();
        out[key] = s.length > 100 ? s.substring(0, 100) : s;
      }
    });
    return out;
  }
}
