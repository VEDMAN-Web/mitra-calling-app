import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Custom Facebook App Event names (`snake_case`, <= 40 chars per Meta limits).
/// Meta Standard Events are keyed via [_standard] and resolved to the Android
/// SDK's `AppEventsConstants` on the native side.
class FbEvent {
  FbEvent._();

  // App lifecycle
  static const appOpen = 'app_open';
  static const appFirstOpen = 'app_first_open';
  static const appSessionStarted = 'app_session_started';
  static const appBackground = 'app_background';
  static const appForeground = 'app_foreground';

  // Auth & onboarding
  static const loginSuccess = 'login_success';
  static const emailOtpRequested = 'email_otp_requested';
  static const otpVerified = 'otp_verification_successful';
  static const loginFailed = 'login_failed';
  static const logout = 'logout';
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

  // Screens / navigation
  static const screenViewed = 'screen_viewed';
  static const buttonClick = 'button_click';
  static const dashboardViewed = 'dashboard_screen_viewed';
  static const usersListViewed = 'users_list_viewed';
  static const chatsListViewed = 'chats_list_viewed';
  static const profileViewed = 'profile_viewed';
  static const editProfileViewed = 'edit_profile_opened';
  static const profileSettingsOpened = 'profile_settings_opened';
  static const privacyPolicyOpened = 'privacy_policy_opened';
  static const termsOpened = 'terms_and_conditions_opened';
  static const helpOpened = 'help_opened';
  static const walletViewed = 'wallet_screen_viewed';
  static const payoutAccountViewed = 'payout_account_viewed';
  static const payoutSummaryViewed = 'payout_summary_viewed';
  static const giftRewardsViewed = 'gift_rewards_viewed';
  static const chatScreenOpened = 'chat_screen_opened';
  static const incomingCallViewed = 'incoming_call_viewed';
  static const outgoingCallViewed = 'outgoing_call_viewed';
  static const videoCallViewed = 'video_call_viewed';
  static const applicationStatusViewed = 'application_status_viewed';

  // Online availability
  static const onlineStatusChanged = 'online_status_changed';
  static const wentOnline = 'partner_went_online';
  static const wentOffline = 'partner_went_offline';
  static const onlineToggleFailed = 'online_toggle_failed';

  // Calls
  static const incomingCallReceived = 'incoming_call_received';
  static const outgoingCallInitiated = 'outgoing_call_initiated';
  static const callConnected = 'call_connected';
  static const callAccepted = 'call_accepted';
  static const callRejected = 'call_rejected';
  static const callEnded = 'call_ended';
  static const callMissed = 'call_missed';
  static const callFailed = 'call_failed';
  static const callDuration = 'call_duration';
  static const callEmojiSent = 'call_emoji_sent';

  // Chat
  static const chatStarted = 'chat_started';
  static const messageSent = 'message_sent';
  static const messageReceived = 'message_received';
  static const imageMessageSent = 'image_message_sent';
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
}

/// Callback signature used in tests to capture outgoing MethodChannel payloads.
typedef FacebookInvoke =
    Future<bool?> Function(String method, Map<String, Object?> arguments);

/// Single Partner App interface to Meta App Events (forwarded over
/// [MethodChannel] to the native Android Facebook SDK initialized by
/// `MainActivity`).
///
/// Rules:
/// * Fire-and-forget: never awaited by callers, never throws, never blocks UI.
/// * Every single event ALWAYS carries `app_type: "partner"` (callers cannot
///   override it) and the current `screen`.
/// * Sensitive PII/financial keys are stripped automatically via [_blockedKeys].
/// * Events logged before initialization are queued (bounded) and flushed on
///   [onSdkReady], or dropped cleanly on [onSdkUnavailable].
class FacebookEvents with WidgetsBindingObserver {
  FacebookEvents._();

  static final FacebookEvents instance = FacebookEvents._();

  static const MethodChannel channel = MethodChannel(
    'com.crushcall.partner/facebook',
  );
  static const String appType = 'partner';
  static const String _firstOpenKey = 'fb_partner_first_open_logged';
  static const int _maxQueue = 50;
  static const Duration _sessionGap = Duration(minutes: 30);

  static const Set<String> _blockedKeys = {
    'email',
    'phone',
    'mobile',
    'password',
    'otp',
    'code',
    'message',
    'text',
    'token',
    'name',
    'upi',
    'upi_id',
    'account_number',
    'pan',
    'ifsc',
  };

  /// Latest screen name; updated via [screenView].
  String currentScreen = 'unknown';

  @visibleForTesting
  FacebookInvoke? invokeOverride;

  bool _ready = false;
  bool _unavailable = false;
  bool _observing = false;
  DateTime? _backgroundedAt;
  final List<_Pending> _queue = [];
  final Map<String, DateTime> _recent = {};

  bool get isReady => _ready;

  /// Clears internal state for deterministic unit tests.
  @visibleForTesting
  void resetForTest() {
    _ready = false;
    _unavailable = false;
    _backgroundedAt = null;
    _queue.clear();
    _recent.clear();
    currentScreen = 'unknown';
    invokeOverride = null;
  }

  // ---- SDK lifecycle ------------------------------------------------------

  /// Marks the native SDK ready and flushes queued startup events.
  Future<void> onSdkReady({bool emitAppEvents = true}) async {
    if (_ready) return;
    _unavailable = false;
    _ready = true;
    final pending = List<_Pending>.of(_queue);
    _queue.clear();
    for (final p in pending) {
      unawaited(_send(p));
    }
    if (emitAppEvents) {
      _startAppEvents();
    }
  }

  /// Marks the SDK unavailable for this run and drops queued events.
  void onSdkUnavailable() {
    _unavailable = true;
    _queue.clear();
  }

  void _startAppEvents() {
    try {
      if (!_observing) {
        _observing = true;
        WidgetsBinding.instance.addObserver(this);
      }
    } catch (_) {}
    log(FbEvent.appOpen);
    log(FbEvent.appSessionStarted);
    unawaited(_logFirstOpenOnce());
  }

  Future<void> _logFirstOpenOnce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_firstOpenKey) ?? false) return;
      await prefs.setBool(_firstOpenKey, true);
      log(FbEvent.appFirstOpen);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    try {
      switch (state) {
        case AppLifecycleState.paused:
          if (_backgroundedAt != null) return;
          _backgroundedAt = DateTime.now();
          log(FbEvent.appBackground);
        case AppLifecycleState.resumed:
          final at = _backgroundedAt;
          if (at == null) return;
          _backgroundedAt = null;
          log(FbEvent.appForeground);
          if (DateTime.now().difference(at) >= _sessionGap) {
            log(FbEvent.appSessionStarted);
          }
        default:
          break;
      }
    } catch (_) {}
  }

  // ---- Core logging -------------------------------------------------------

  /// Logs a custom Partner App event.
  void log(String name, [Map<String, Object?>? params]) =>
      _enqueue(_Pending(name: name, params: buildParams(params)));

  /// Logs a Meta Standard Event (`completed_registration`,
  /// `initiated_checkout`, `viewed_content`, `searched`, `added_to_wishlist`).
  void _standard(
    String key,
    Map<String, Object?> params, {
    double? valueToSum,
  }) => _enqueue(
    _Pending(
      name: 'standard:$key',
      standard: key,
      valueToSum: valueToSum,
      params: buildParams(params),
    ),
  );

  /// Builds sanitized params with `app_type: "partner"` strictly enforced.
  @visibleForTesting
  Map<String, Object> buildParams([Map<String, Object?>? params]) {
    final out = <String, Object>{
      'app_type': appType,
      'screen': currentScreen,
    };
    if (params != null) {
      for (final e in params.entries) {
        final v = e.value;
        if (v == null || e.key == 'app_type') continue;
        if (_blockedKeys.contains(e.key.toLowerCase())) continue;
        if (v is bool) {
          out[e.key] = v ? 1 : 0;
        } else if (v is int || v is double) {
          out[e.key] = v;
        } else if (v is num) {
          out[e.key] = v.toDouble();
        } else {
          final s = v.toString();
          out[e.key] = s.length > 100 ? s.substring(0, 100) : s;
        }
      }
    }
    return out;
  }

  void _enqueue(_Pending p) {
    if (_unavailable) return;
    final key = '${p.name}|${p.params}|${p.valueToSum}';
    final now = DateTime.now();
    final last = _recent[key];
    if (last != null && now.difference(last).inMilliseconds < 400) return;
    _recent[key] = now;
    if (_recent.length > 64) {
      _recent.removeWhere((_, t) => now.difference(t).inSeconds > 5);
    }
    if (!_ready) {
      if (_queue.length < _maxQueue) _queue.add(p);
      return;
    }
    unawaited(_send(p));
  }

  Future<void> _send(_Pending p) async {
    final args = <String, Object?>{
      'name': p.standard == null ? p.name : null,
      'standard': p.standard,
      'valueToSum': p.valueToSum,
      'params': p.params,
    };
    try {
      final invoker = invokeOverride;
      final ok = invoker != null
          ? await invoker('logEvent', args)
          : await channel.invokeMethod<bool>('logEvent', args);
      if (kDebugMode) debugPrint('[fb-events] ${p.name} ${p.params} ok=$ok');
    } catch (e) {
      if (kDebugMode) debugPrint('[fb-events] ${p.name} failed: $e');
    }
  }

  // ---- Screens & Buttons --------------------------------------------------

  /// Tracks button and menu row taps forwarded from [AnalyticsService.logButtonClick].
  void buttonClick(String buttonName) =>
      log(FbEvent.buttonClick, {'button_name': buttonName});

  /// Tracks route/tab visibility (called by `AnalyticsService.logScreenView`).
  void screenView(String screen) {
    currentScreen = screen;
    switch (screen) {
      case 'home' || 'home_home' || 'home_dashboard':
        log(FbEvent.dashboardViewed);
      case 'home_users':
        log(FbEvent.usersListViewed);
      case 'home_chats':
        log(FbEvent.chatsListViewed);
      case 'home_rewards' || 'home_gifts':
        log(FbEvent.giftRewardsViewed);
      case 'home_me' || 'home_profile':
        log(FbEvent.profileViewed);
      case 'wallet':
        log(FbEvent.walletViewed);
      case 'payout_account':
        log(FbEvent.payoutAccountViewed);
      case 'payout_summary':
        log(FbEvent.payoutSummaryViewed);
      case 'chat_details':
        log(FbEvent.chatScreenOpened);
      case 'incoming_call':
        log(FbEvent.incomingCallViewed);
      case 'outgoing_call':
        log(FbEvent.outgoingCallViewed);
      case 'video_call':
        log(FbEvent.videoCallViewed);
      case 'create_profile':
        log(FbEvent.editProfileViewed);
      case 'application_status':
        log(FbEvent.applicationStatusViewed);
      case 'profile_settings':
        log(FbEvent.profileSettingsOpened);
      case 'terms_conditions':
        log(FbEvent.termsOpened);
      case 'privacy_policy':
        log(FbEvent.privacyPolicyOpened);
      case 'help_support':
        log(FbEvent.helpOpened);
      case 'splash' || 'web_view':
        break;
      default:
        log(FbEvent.screenViewed, {'screen_name': screen});
    }
  }

  // ---- Auth & Onboarding --------------------------------------------------

  void emailOtpRequested() => log(FbEvent.emailOtpRequested);

  void otpVerified() => log(FbEvent.otpVerified, {'method': 'email_otp'});

  void login(String method) => log(FbEvent.loginSuccess, {'method': method});

  void loginFailed(String method) =>
      log(FbEvent.loginFailed, {'method': method});

  /// Meta Standard Event `CompleteRegistration`.
  void registrationCompleted(String method) =>
      _standard('completed_registration', {'fb_registration_method': method});

  void logout() => log(FbEvent.logout);

  void accountDeletionInitiated() => log(FbEvent.accountDeletionInitiated);

  void accountDeletionCompleted() => log(FbEvent.accountDeletionCompleted);

  void profileCreationStarted() => log(FbEvent.profileCreationStarted);

  void profileCompleted() {
    log(FbEvent.profileCompleted);
    registrationCompleted('partner_profile');
  }

  void profileUpdated() => log(FbEvent.profileUpdated);

  void idDocumentSubmitted(String documentType) =>
      log(FbEvent.idDocumentSubmitted, {'document_type': documentType});

  void selfieVerificationSubmitted() => log(FbEvent.selfieVerificationSubmitted);

  void selfieVerificationFailed() => log(FbEvent.selfieVerificationFailed);

  void applicationStatusChecked(String status) =>
      log(FbEvent.applicationStatusChecked, {'verification_status': status});

  void partnerApproved() => log(FbEvent.partnerApproved);

  // ---- Availability / Online status ---------------------------------------

  void onlineStatusChanged({required bool isOnline}) {
    log(FbEvent.onlineStatusChanged, {'is_online': isOnline});
    log(isOnline ? FbEvent.wentOnline : FbEvent.wentOffline);
  }

  void onlineToggleFailed() => log(FbEvent.onlineToggleFailed);

  // ---- Calls --------------------------------------------------------------

  void callEvent(
    String event, {
    String direction = 'incoming',
    String callType = 'video',
    String? targetUserId,
    String? callStatus,
    int? durationSec,
  }) => log(event, {
    'call_direction': direction,
    'call_type': callType,
    'target_user_id': targetUserId,
    'call_status': callStatus,
    'call_duration': durationSec,
  });

  void callAccepted({String direction = 'incoming'}) =>
      callEvent(FbEvent.callAccepted, direction: direction);

  void callRejected({String direction = 'incoming'}) =>
      callEvent(FbEvent.callRejected, direction: direction);

  void callDuration(
    int seconds, {
    String direction = 'incoming',
    String? targetUserId,
  }) => log(FbEvent.callDuration, {
    'call_direction': direction,
    'call_type': 'video',
    'target_user_id': targetUserId,
    'call_duration': seconds,
  });

  void callEmojiSent({String? emojiId, String direction = 'incoming'}) => log(
    FbEvent.callEmojiSent,
    {'emoji_id': emojiId, 'call_direction': direction, 'call_type': 'video'},
  );

  // ---- Chat ---------------------------------------------------------------

  void chatStarted() => log(FbEvent.chatStarted);

  void messageSent() => log(FbEvent.messageSent, {'action': 'send_message'});

  void messageReceived() =>
      log(FbEvent.messageReceived, {'action': 'receive_message'});

  void imageMessageSent() =>
      log(FbEvent.imageMessageSent, {'action': 'send_image'});

  void callRequestAccepted() => log(FbEvent.callRequestAccepted);

  void callRequestDeferred() => log(FbEvent.callRequestDeferred);

  // ---- Gifts & Media ------------------------------------------------------

  void giftReceived({String? giftId, int? diamonds, num? bonusInr}) =>
      log(FbEvent.giftReceived, {
        'gift_id': giftId,
        'diamond_amount': diamonds,
        'bonus_inr': bonusInr?.toDouble(),
        'currency': 'INR',
      });

  void mediaUploaded({required bool isReel}) =>
      log(FbEvent.mediaUploaded, {'media_type': isReel ? 'reel' : 'post'});

  void mediaUploadFailed({required bool isReel}) =>
      log(FbEvent.mediaUploadFailed, {'media_type': isReel ? 'reel' : 'post'});

  // ---- Wallet & Payouts ---------------------------------------------------

  void walletTabSelected(String tab) =>
      log(FbEvent.walletTabSelected, {'tab': tab});

  void payoutAccountSaved(String method) =>
      log(FbEvent.payoutAccountSaved, {'payout_method': method});

  void payoutAccountFailed(String method) =>
      log(FbEvent.payoutAccountFailed, {'payout_method': method});

  void withdrawalRequested({required num amountInr}) =>
      log(FbEvent.withdrawalRequested, {
        'amount_inr': amountInr.toDouble(),
        'currency': 'INR',
      });

  void withdrawalFailed() => log(FbEvent.withdrawalFailed);

  // ---- Safety -------------------------------------------------------------

  void userBlocked() => log(FbEvent.userBlocked);

  void userUnblocked() => log(FbEvent.userUnblocked);

  void userReported() => log(FbEvent.userReported);
}

class _Pending {
  _Pending({
    required this.name,
    required this.params,
    this.standard,
    this.valueToSum,
  });

  final String name;
  final String? standard;
  final double? valueToSum;
  final Map<String, Object> params;
}
