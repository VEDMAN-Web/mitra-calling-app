import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

import '../crash/crash_reporter.dart';
import '../facebook/facebook_events.dart';

/// Event names (snake_case, <= 40 chars, per Firebase limits).
class AnalyticsEvents {
  AnalyticsEvents._();

  static const String buttonTap = 'button_tap';
  static const String tabSelected = 'tab_selected';
  static const String menuSelected = 'menu_selected';
  static const String userAction = 'user_action';

  static const String loginStarted = 'login_started';
  static const String loginSuccess = 'login'; // Firebase recommended name
  static const String loginFailed = 'login_failed';
  static const String signUp = 'sign_up'; // Firebase recommended name
  static const String logout = 'logout';
  static const String accountDeleted = 'account_deleted';

  static const String favoriteAdded = 'favorite_added';
  static const String favoriteRemoved = 'favorite_removed';

  static const String callRequested = 'call_requested';
  static const String callStarted = 'call_started';
  static const String callCompleted = 'call_completed';
  static const String callDeclined = 'call_declined';
  static const String callIncoming = 'call_incoming';

  static const String chatOpened = 'chat_opened';
  static const String chatMessageSent = 'chat_message_sent';
  static const String chatMessageReceived = 'chat_message_received';
  static const String chatImageSent = 'chat_image_sent';

  static const String purchaseStarted = 'purchase_started';
  static const String purchaseCompleted = 'purchase'; // Firebase recommended name
  static const String purchaseFailed = 'purchase_failed';
  static const String giftSent = 'gift_sent';
  static const String reelViewed = 'reel_viewed';
}

/// The one place the app talks to Firebase Analytics.
///
/// Rules:
/// * Never blocks or throws: every call is fire-and-forget and swallowed on
///   error, so analytics can never affect UI or business logic.
/// * A no-op until [enable] is called (tests, or Firebase failed to start).
/// * Callers pass only non-sensitive values (screen / button / action names,
///   counts, booleans). Never message text, emails, phone numbers, OTPs or
///   passwords: [_sanitize] also drops obviously unsafe keys as a backstop.
class AnalyticsService {
  AnalyticsService._();

  static final AnalyticsService instance = AnalyticsService._();

  FirebaseAnalytics? _analytics;

  /// Latest screen shown (set by the route observer / tab changes), added to
  /// every event as `screen_name`.
  String currentScreen = 'unknown';

  /// Screen name of the Home tab currently selected.
  String homeScreen = 'home_discover';

  bool get isEnabled => _analytics != null;

  /// Call once, after `Firebase.initializeApp`.
  void enable() {
    try {
      _analytics = FirebaseAnalytics.instance;
      unawaited(_analytics!.setAnalyticsCollectionEnabled(true));
    } catch (e) {
      _analytics = null;
      _debug('enable failed: $e');
    }
  }

  static const _blockedKeys = {
    'email',
    'phone',
    'password',
    'otp',
    'code',
    'message',
    'text',
    'token',
  };

  Map<String, Object>? _sanitize(Map<String, Object?>? params) {
    final out = <String, Object>{'screen_name': currentScreen};
    if (params != null) {
      for (final e in params.entries) {
        final v = e.value;
        if (v == null || _blockedKeys.contains(e.key.toLowerCase())) continue;
        // Firebase accepts only String / num; booleans become 1 / 0.
        if (v is bool) {
          out[e.key] = v ? 1 : 0;
        } else if (v is num) {
          out[e.key] = v;
        } else {
          final s = v.toString();
          out[e.key] = s.length > 100 ? s.substring(0, 100) : s;
        }
      }
    }
    return out;
  }

  void logEvent(String name, [Map<String, Object?>? params]) {
    // Breadcrumb for crash reports: the event name only, never its params.
    CrashReporter.log('event: $name');
    final a = _analytics;
    if (a == null) return;
    try {
      unawaited(
        a
            .logEvent(name: name, parameters: _sanitize(params))
            .catchError((Object e) => _debug('logEvent $name failed: $e')),
      );
      _debug('$name ${params ?? ''}');
    } catch (e) {
      _debug('logEvent $name failed: $e');
    }
  }

  /// A screen became visible.
  void logScreenView(String screenName) {
    currentScreen = screenName;
    FacebookEvents.instance.screenView(screenName);
    CrashReporter.setKey('screen_name', screenName);
    CrashReporter.log('screen: $screenName');
    final a = _analytics;
    if (a == null) return;
    try {
      unawaited(
        a
            .logScreenView(screenName: screenName, screenClass: screenName)
            .catchError((Object e) => _debug('screen_view failed: $e')),
      );
      _debug('screen_view $screenName');
    } catch (e) {
      _debug('screen_view failed: $e');
    }
  }

  /// Any button / icon tap.
  void buttonTap(String button, {Map<String, Object?>? extra}) =>
      logEvent(AnalyticsEvents.buttonTap, {'button_name': button, ...?extra});

  void tabSelected(String tab) =>
      logEvent(AnalyticsEvents.tabSelected, {'tab_name': tab});

  void menuSelected(String item) =>
      logEvent(AnalyticsEvents.menuSelected, {'menu_item': item});

  /// Internal user id (never an email / phone) + guest / registered type.
  void setUser({required String? userId, required bool isGuest}) {
    CrashReporter.setUserId(userId);
    final a = _analytics;
    if (a == null) return;
    try {
      unawaited(a.setUserId(id: userId));
      unawaited(
        a.setUserProperty(
          name: 'user_type',
          value: userId == null ? null : (isGuest ? 'guest' : 'registered'),
        ),
      );
    } catch (e) {
      _debug('setUser failed: $e');
    }
  }

  void clearUser() => setUser(userId: null, isGuest: true);

  void _debug(String m) {
    if (kDebugMode) debugPrint('[analytics] $m');
  }
}
