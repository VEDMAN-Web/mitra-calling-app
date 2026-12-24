import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Event names. Custom events are snake_case (<= 40 chars, Meta limit).
/// Meta Standard Events are NOT named here: they are sent by key (see
/// [FacebookEvents._standard]) and resolved to the SDK's own constants on
/// the Android side, so no standard name is ever invented.
class FbEvent {
  FbEvent._();

  // App
  static const appOpen = 'app_open';
  static const appFirstOpen = 'app_first_open';
  static const appSessionStarted = 'app_session_started';
  static const appBackground = 'app_background';
  static const appForeground = 'app_foreground';

  // Auth
  static const loginSuccess = 'login_success';
  static const guestLogin = 'guest_login';
  static const emailOtpRequested = 'email_otp_requested';
  static const otpVerified = 'otp_verification_successful';
  static const loginFailed = 'login_failed';
  static const logout = 'logout';
  static const accountDeletionInitiated = 'account_deletion_initiated';
  static const accountDeletionCompleted = 'account_deletion_completed';

  // Screens / discover
  static const screenViewed = 'screen_viewed';
  static const discoverViewed = 'discover_screen_viewed';
  static const reelsViewed = 'reels_screen_viewed';
  static const chatsListViewed = 'chats_list_viewed';
  static const favoritesViewed = 'favorites_screen_viewed';
  static const partnerProfileViewed = 'partner_profile_viewed';
  static const partnerDetailsViewed = 'partner_profile_details_viewed';
  static const favoriteAdded = 'partner_favorite_added';
  static const favoriteRemoved = 'partner_favorite_removed';
  static const reelViewed = 'reel_viewed';
  static const reelChatClicked = 'reel_chat_clicked';

  // Calls
  static const callButtonClicked = 'call_button_clicked';
  static const videoCallInitiated = 'video_call_initiated';
  static const callConnected = 'call_connected';
  static const callAccepted = 'call_accepted';
  static const callRejected = 'call_rejected';
  static const callEnded = 'call_ended';
  static const callFailed = 'call_failed';
  static const callDuration = 'call_duration';

  // Chat
  static const chatScreenOpened = 'chat_screen_opened';
  static const chatStarted = 'chat_started';
  static const sayHelloClicked = 'say_hello_clicked';
  static const messageSent = 'message_sent';
  static const imageMessageSent = 'image_message_sent';
  static const giftSent = 'gift_sent';
  static const giftFailed = 'gift_failed';

  // Diamonds
  static const diamondStoreOpened = 'diamond_store_opened';
  static const diamondBalanceViewed = 'diamond_balance_viewed';
  static const diamondPackageSelected = 'diamond_package_selected';
  static const purchaseInitiated = 'purchase_initiated';
  static const purchaseCancelled = 'purchase_cancelled';
  static const purchaseFailed = 'purchase_failed';

  // Profile / settings
  static const profileViewed = 'profile_viewed';
  static const profileUpdated = 'profile_updated';
  static const editProfileOpened = 'edit_profile_opened';
  static const settingsOpened = 'settings_opened';
  static const languageChanged = 'language_changed';
  static const notificationSettingsChanged = 'notification_settings_changed';
  static const permissionChanged = 'permission_setting_changed';
  static const helpOpened = 'help_opened';
  static const privacyPolicyOpened = 'privacy_policy_opened';
  static const termsOpened = 'terms_and_conditions_opened';

  // Safety
  static const partnerBlocked = 'partner_blocked';
  static const partnerReported = 'partner_reported';
}

/// The one place the app talks to Meta App Events (via the Android SDK that
/// `MainActivity` initializes with the Remote Config values).
///
/// Rules (same spirit as `AnalyticsService`):
/// * Fire-and-forget: never awaited by callers, never throws, never blocks
///   the UI.
/// * Every event carries `app_type: user` (the Partner app shares the same
///   Facebook App ID) and the current `screen`.
/// * Callers pass only non-sensitive values; [_blockedKeys] is a backstop
///   that drops obviously sensitive keys.
/// * Events logged before the SDK is ready are queued (bounded); if the SDK
///   never becomes available they are dropped.
class FacebookEvents with WidgetsBindingObserver {
  FacebookEvents._();

  static final FacebookEvents instance = FacebookEvents._();

  static const _channel = MethodChannel('com.crushcall.realvideo/facebook');
  static const appType = 'user';
  static const _firstOpenKey = 'fb_first_open_logged';
  static const _maxQueue = 50;
  static const _sessionGap = Duration(minutes: 30);

  static const _blockedKeys = {
    'email',
    'phone',
    'password',
    'otp',
    'code',
    'message',
    'text',
    'token',
    'name',
  };

  /// Latest screen name; set by whoever reports screen views.
  String currentScreen = 'unknown';

  bool _ready = false;
  bool _unavailable = false;
  bool _observing = false;
  DateTime? _backgroundedAt;
  final List<_Pending> _queue = [];
  final Map<String, DateTime> _recent = {};

  bool get isReady => _ready;

  // ---- lifecycle of the SDK ----------------------------------------------

  /// The SDK was initialized with the Remote Config values.
  Future<void> onSdkReady() async {
    if (_ready) return;
    _ready = true;
    for (final p in _queue) {
      unawaited(_send(p));
    }
    _queue.clear();
    _startAppEvents();
  }

  /// The SDK will not start this run (no values / failure): drop everything.
  void onSdkUnavailable() {
    _unavailable = true;
    _queue.clear();
  }

  void _startAppEvents() {
    if (!_observing) {
      _observing = true;
      WidgetsBinding.instance.addObserver(this);
    }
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
          // `paused` fires once per backgrounding (not for `inactive`
          // blips such as permission dialogs).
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

  // ---- logging -----------------------------------------------------------

  /// A custom event.
  void log(String name, [Map<String, Object?>? params]) =>
      _enqueue(_Pending(name: name, params: _build(params)));

  /// A Meta Standard Event, by key (`completed_registration`,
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
      params: _build(params),
    ),
  );

  /// Meta's Purchase standard event (amount + currency).
  void _purchase(double amount, String currency, Map<String, Object?> params) =>
      _enqueue(
        _Pending(
          name: 'standard:purchase',
          purchaseAmount: amount,
          purchaseCurrency: currency,
          params: _build(params),
        ),
      );

  Map<String, Object> _build(Map<String, Object?>? params) {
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
    // Same event, same params, within 400 ms: a duplicate callback.
    final key = '${p.name}|${p.params}|${p.valueToSum}|${p.purchaseAmount}';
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
    try {
      final ok = p.purchaseAmount != null
          ? await _channel.invokeMethod<bool>('logPurchase', {
              'amount': p.purchaseAmount,
              'currency': p.purchaseCurrency,
              'params': p.params,
            })
          : await _channel.invokeMethod<bool>('logEvent', {
              'name': p.standard == null ? p.name : null,
              'standard': p.standard,
              'valueToSum': p.valueToSum,
              'params': p.params,
            });
      if (kDebugMode) debugPrint('[fb-events] ${p.name} ${p.params} ok=$ok');
    } catch (e) {
      if (kDebugMode) debugPrint('[fb-events] ${p.name} failed: $e');
    }
  }

  // ---- screens -----------------------------------------------------------

  /// A screen became visible (called from `AnalyticsService.logScreenView`).
  void screenView(String screen) {
    currentScreen = screen;
    switch (screen) {
      case 'home_discover':
        log(FbEvent.discoverViewed);
      case 'home_reels':
        log(FbEvent.reelsViewed);
      case 'home_chats':
        log(FbEvent.chatsListViewed);
      case 'home_diamonds':
        log(FbEvent.diamondStoreOpened);
        log(FbEvent.diamondBalanceViewed);
      case 'home_me':
        log(FbEvent.profileViewed);
      case 'favorites':
        log(FbEvent.favoritesViewed);
      case 'profile_details':
        _standard('viewed_content', {'fb_content_type': 'partner_profile'});
        log(FbEvent.partnerProfileViewed);
      case 'chat_details':
        log(FbEvent.chatScreenOpened);
      case 'edit_profile':
        log(FbEvent.editProfileOpened);
      case 'splash' || 'web_view':
        break; // web_view is reported by its menu item.
      default:
        log(FbEvent.screenViewed, {'screen_name': screen});
    }
  }

  // ---- auth --------------------------------------------------------------

  void login(String method) {
    log(FbEvent.loginSuccess, {'method': method});
    if (method == 'guest') log(FbEvent.guestLogin);
  }

  void loginFailed(String method) =>
      log(FbEvent.loginFailed, {'method': method});

  void emailOtpRequested() => log(FbEvent.emailOtpRequested);

  void otpVerified() => log(FbEvent.otpVerified, {'method': 'email'});

  /// Meta Standard Event CompleteRegistration.
  void registrationCompleted(String method) =>
      _standard('completed_registration', {'fb_registration_method': method});

  void logout() => log(FbEvent.logout);

  void accountDeletionInitiated() => log(FbEvent.accountDeletionInitiated);

  void accountDeletionCompleted() => log(FbEvent.accountDeletionCompleted);

  // ---- partners ----------------------------------------------------------

  void partnerDetailsViewed(String partnerId) => log(
    FbEvent.partnerDetailsViewed,
    {'partner_id': partnerId},
  );

  void favorite({required bool added, required String source}) => log(
    added ? FbEvent.favoriteAdded : FbEvent.favoriteRemoved,
    {'source': source, 'action': added ? 'favorite_add' : 'favorite_remove'},
  );

  void reelViewed(int index) => log(FbEvent.reelViewed, {'reel_index': index});

  void reelChatClicked() => log(FbEvent.reelChatClicked, {'action': 'chat'});

  void partnerBlocked() => log(FbEvent.partnerBlocked);

  void partnerReported() => log(FbEvent.partnerReported);

  // ---- calls -------------------------------------------------------------

  void callButtonClicked({String? partnerId, String source = 'discover'}) =>
      log(FbEvent.callButtonClicked, {
        'partner_id': partnerId,
        'source': source,
        'action': 'call',
        'call_type': 'video',
      });

  void callEvent(
    String event, {
    String? partnerId,
    String callType = 'real',
    String? callStatus,
    int? durationSec,
  }) => log(event, {
    'partner_id': partnerId,
    'call_type': callType,
    'call_status': callStatus,
    'call_duration': durationSec,
  });

  void callDuration(int seconds, {String? partnerId, String? callType}) =>
      log(FbEvent.callDuration, {
        'partner_id': partnerId,
        'call_type': callType ?? 'real',
        'call_duration': seconds,
      });

  // ---- chat / gifts ------------------------------------------------------

  void chatStarted() => log(FbEvent.chatStarted);

  void sayHelloClicked(String partnerId) =>
      log(FbEvent.sayHelloClicked, {'partner_id': partnerId});

  void messageSent() => log(FbEvent.messageSent, {'action': 'send_message'});

  void imageMessageSent() =>
      log(FbEvent.imageMessageSent, {'action': 'send_image'});

  void giftSent({String? giftId, int? diamonds, String? partnerId}) =>
      log(FbEvent.giftSent, {
        'gift_id': giftId,
        'diamond_amount': diamonds,
        'partner_id': partnerId,
      });

  void giftFailed() => log(FbEvent.giftFailed);

  // ---- diamonds / purchases ---------------------------------------------

  static const currency = 'INR';

  void diamondPackageSelected({String? packageId, int? diamonds, num? price}) =>
      log(FbEvent.diamondPackageSelected, {
        'diamond_package': packageId,
        'diamonds': diamonds,
        'amount': price?.toDouble(),
        'currency': currency,
      });

  /// Meta Standard Event InitiatedCheckout.
  void purchaseInitiated({String? packageId, int? diamonds, num? price}) =>
      _standard(
        'initiated_checkout',
        {
          'fb_content_type': 'diamond_package',
          'fb_content_id': packageId,
          'fb_currency': currency,
          'diamond_package': packageId,
          'diamonds': diamonds,
          'amount': price?.toDouble(),
          'currency': currency,
        },
        valueToSum: price?.toDouble(),
      );

  /// Meta Standard Event Purchase: only after the server verified payment.
  void purchaseCompleted({String? packageId, int? diamonds, num? price}) {
    if (price == null) return;
    _purchase(price.toDouble(), currency, {
      'fb_content_type': 'diamond_package',
      'fb_content_id': packageId,
      'diamond_package': packageId,
      'diamonds': diamonds,
      'amount': price.toDouble(),
      'currency': currency,
    });
  }

  void purchaseFailed({
    required bool cancelled,
    String? packageId,
    num? price,
  }) => log(cancelled ? FbEvent.purchaseCancelled : FbEvent.purchaseFailed, {
    'diamond_package': packageId,
    'amount': price?.toDouble(),
    'currency': currency,
  });

  // ---- profile / settings -----------------------------------------------

  void profileUpdated() => log(FbEvent.profileUpdated);

  void languageChanged(String languageCode) =>
      log(FbEvent.languageChanged, {'language': languageCode});

  void permissionToggled(String type, {required bool notifications}) {
    log(FbEvent.permissionChanged, {'permission': type});
    if (notifications) log(FbEvent.notificationSettingsChanged);
  }

  /// A Profile-tab menu row was tapped (`ProfileMenuType.name`).
  void profileMenuOpened(String type) {
    switch (type) {
      case 'privacyPolicy':
        log(FbEvent.privacyPolicyOpened);
      case 'termsConditions':
        log(FbEvent.termsOpened);
      case 'helpSupport':
        log(FbEvent.helpOpened);
      case 'safetyPrivacy':
        log(FbEvent.settingsOpened, {'section': 'safety_privacy'});
      default:
        break;
    }
  }
}

class _Pending {
  _Pending({
    required this.name,
    required this.params,
    this.standard,
    this.valueToSum,
    this.purchaseAmount,
    this.purchaseCurrency,
  });

  final String name;
  final String? standard;
  final double? valueToSum;
  final double? purchaseAmount;
  final String? purchaseCurrency;
  final Map<String, Object> params;
}
