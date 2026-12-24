import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../crash/crash_reporter.dart';
import '../facebook/facebook_events.dart';

/// Event names. One place, snake_case (<= 40 chars for Firebase GA4).
class AnalyticsEvents {
  AnalyticsEvents._();

  static const screenView = 'screen_view'; // Firebase standard
  static const buttonClick = 'button_click';
  static const tabSelected = 'tab_selected';
  static const userAction = 'user_action';

  // Auth & onboarding
  static const login = 'login'; // Firebase standard
  static const signUp = 'sign_up'; // Firebase standard
  static const logout = 'logout';
  static const loginOtpRequested = 'login_otp_requested';
  static const otpVerified = 'otp_verification_successful';
  static const loginFailed = 'login_failed';
  static const accountDeletionInitiated = 'account_deletion_initiated';
  static const accountDeletionCompleted = 'account_deletion_completed';
  static const profileCreationStarted = 'profile_creation_started';
  static const profileCompleted = 'profile_completed';
  static const profileUpdated = 'profile_updated';
  static const idDocumentSubmitted = 'id_document_submitted';
  static const selfieVerificationSubmitted = 'selfie_verification_submitted';
  static const selfieVerificationFailed = 'selfie_verification_failed';
  static const applicationStatusChecked = 'application_status_checked';
  static const partnerApproved = 'partner_approved';

  // Availability
  static const availabilityToggled = 'availability_toggled';
  static const onlineToggleFailed = 'online_toggle_failed';

  // Calls
  static const callReceived = 'call_received';
  static const callStarted = 'call_started';
  static const callAccepted = 'call_accepted';
  static const callRejected = 'call_rejected';
  static const callConnected = 'call_connected';
  static const callMissed = 'call_missed';
  static const callEnded = 'call_ended';
  static const callFailed = 'call_failed';
  static const callEmojiSent = 'call_emoji_sent';

  // Chat
  static const chatStarted = 'chat_started';
  static const chatMessageSent = 'chat_message_sent';
  static const chatMessageReceived = 'chat_message_received';
  static const callRequestAccepted = 'chat_call_request_accepted';
  static const callRequestDeferred = 'chat_call_request_deferred';

  // Gifts & media
  static const giftReceived = 'gift_received';
  static const mediaUploaded = 'partner_media_uploaded';
  static const mediaUploadFailed = 'partner_media_upload_failed';

  // Wallet & payouts
  static const walletTabSelected = 'wallet_tab_selected';
  static const payoutAccountSaved = 'payout_account_saved';
  static const payoutAccountFailed = 'payout_account_failed';
  static const withdrawalRequested = 'withdrawal_requested';
  static const withdrawalFailed = 'withdrawal_failed';

  // Safety
  static const userBlocked = 'user_blocked';
  static const userUnblocked = 'user_unblocked';
  static const userReported = 'user_reported';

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

  FirebaseAnalytics? _analytics;
  String _currentScreen = 'unknown';

  @visibleForTesting
  void Function(String name, Map<String, Object> params)? eventObserver;

  @visibleForTesting
  void Function(String screenName)? screenObserver;

  bool get isEnabled => _analytics != null;

  /// Screen the user is on now; attached to taps and actions.
  String get currentScreen => _currentScreen;

  /// Initialises Firebase (reusing the existing [DefaultFirebaseOptions]) and
  /// Analytics. A failure leaves analytics disabled; the app keeps working.
  Future<void> init() async {
    try {
      await ensureFirebaseInitialized();
      if (Firebase.apps.isEmpty) return;
      final analytics = FirebaseAnalytics.instance;
      await analytics.setAnalyticsCollectionEnabled(true);
      await analytics.setUserProperty(name: 'user_type', value: 'partner');
      _analytics = analytics;
    } catch (e) {
      debugPrint('Analytics disabled: $e');
    }
  }

  /// Initialises the default Firebase app exactly once. Shared with
  /// Crashlytics so there is never a second initialisation.
  static Future<void> ensureFirebaseInitialized() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
    } catch (e, s) {
      debugPrint('Firebase init failed: $e\n$s');
    }
  }

  // ── Generic ──────────────────────────────────────────────────────────

  void logEvent(String name, [Map<String, Object?> params = const {}]) {
    CrashReporter.instance.log('event: $name on $_currentScreen');
    final clean = _sanitize({
      'screen_name': _currentScreen,
      'app_type': 'partner',
      'user_type': 'partner',
      ...params,
    });
    eventObserver?.call(name, clean);
    final analytics = _analytics;
    if (analytics == null) return;
    try {
      unawaited(
        analytics
            .logEvent(name: name, parameters: clean)
            .catchError((Object e) => debugPrint('Analytics error: $e')),
      );
    } catch (e) {
      debugPrint('Analytics error: $e');
    }
  }

  // ── Navigation ───────────────────────────────────────────────────────

  void logScreenView(String screenName, {String? screenClass}) {
    _currentScreen = screenName;
    CrashReporter.instance.setScreen(screenName);
    CrashReporter.instance.log('screen: $screenName');
    screenObserver?.call(screenName);
    FacebookEvents.instance.screenView(screenName);
    final analytics = _analytics;
    if (analytics == null) return;
    unawaited(
      analytics
          .logScreenView(
            screenName: screenName,
            screenClass: screenClass ?? screenName,
          )
          .catchError((Object e) => debugPrint('Analytics error: $e')),
    );
  }

  void logTabSelected(String tabName) {
    logEvent(AnalyticsEvents.tabSelected, {'tab_name': tabName});
    logScreenView('home_$tabName');
  }

  // ── Interactions ─────────────────────────────────────────────────────

  /// A button, icon or menu item was tapped. [name] must be a fixed name
  /// (e.g. a label constant), never user-entered or dynamic text.
  void logButtonClick(String name) {
    final s = slug(name);
    logEvent(AnalyticsEvents.buttonClick, {'button_name': s});
    FacebookEvents.instance.buttonClick(s);
  }

  void logAction(String action, {Map<String, Object?> params = const {}}) =>
      logEvent(AnalyticsEvents.userAction, {
        'action_type': slug(action),
        ...params,
      });

  // ── Auth & Onboarding ────────────────────────────────────────────────

  void logLogin({String method = 'email_otp'}) =>
      logEvent(AnalyticsEvents.login, {'method': method});

  void logSignUp({String method = 'email_otp'}) =>
      logEvent(AnalyticsEvents.signUp, {'method': method});

  void logLoginFailed({String method = 'email_otp'}) =>
      logEvent(AnalyticsEvents.loginFailed, {'method': method});

  void setUserId(String? userId) {
    final clean = (userId == null || userId.trim().isEmpty)
        ? null
        : userId.trim();
    CrashReporter.instance.setUserId(clean);
    final analytics = _analytics;
    if (analytics == null) return;
    unawaited(analytics.setUserId(id: clean).catchError((_) {}));
  }

  void logLogout() {
    logEvent(AnalyticsEvents.logout);
    setUserId(null);
  }

  // ── Gifts & Wallet ───────────────────────────────────────────────────

  void logGiftReceived({String? giftId, int? diamonds, num? bonusInr}) =>
      logEvent(AnalyticsEvents.giftReceived, {
        'gift_id': ?giftId,
        'diamond_amount': ?diamonds,
        if (bonusInr != null) 'bonus_inr': bonusInr.toDouble(),
        'currency': 'INR',
      });

  void logWithdrawalRequested({required num amountInr}) => logEvent(
    AnalyticsEvents.withdrawalRequested,
    {'amount_inr': amountInr.toDouble(), 'currency': 'INR'},
  );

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
    r'phone|mobile|otp|pass(word)?|email|token|message_text|^text$|^body$|name$|^upi(_id)?$|^account_number$|^ifsc$|^pan$',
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
