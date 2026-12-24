import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

/// Parsed chat push notification payload for foreground banner display.
class PushChatMessage {
  const PushChatMessage({
    required this.conversationId,
    required this.title,
    required this.body,
    this.messageId,
    this.avatarUrl,
  });

  final String conversationId;
  final String title;
  final String body;
  final String? messageId;
  final String? avatarUrl;
}

/// Manages OneSignal push notifications for partner chat messages across all
/// app states (foreground, background, terminated), with deduplication between
/// live Socket `message:new` events and OneSignal pushes.
///
/// - Registers backend user `_id` (registered + guest) via [login].
/// - Clears it on [logout].
/// - Suppresses duplicate notifications via [shouldDisplayMessageNotification]
///   (by exact `messageId` and by `conversationId` + message body fingerprint).
/// - Suppresses banners for the conversation currently open in
///   `ChatDetailsScreen` via [setActiveConversation] / [clearActiveConversation].
/// - Routes tapped pushes straight to the conversation (including cold starts).
///
/// Safe by design: never throws and is a no-op on unsupported platforms/tests.
class OneSignalPushService {
  OneSignalPushService._();

  static final OneSignalPushService instance = OneSignalPushService._();

  static const String appId = 'd636ec27-2d45-45bf-a8b6-31199061af81';
  static const String androidChannelId = 'partner_messages_v2';

  static const Duration _idDedupTtl = Duration(seconds: 60);
  static const Duration _fingerprintDedupTtl = Duration(seconds: 15);
  static const int _maxDedupEntries = 100;

  bool _initialized = false;
  String? _pendingConversationId;
  String? _activeConversationId;
  void Function(String conversationId)? _onMessagePushTap;
  void Function(PushChatMessage message)? _onForegroundMessage;

  final Map<String, DateTime> _seenMessageIds = {};
  final Map<String, DateTime> _seenFingerprints = {};

  bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Initializes OneSignal once on app start (`main.dart`).
  void init() {
    if (_initialized || !_supported) return;
    _initialized = true;
    try {
      if (kDebugMode) {
        OneSignal.Debug.setLogLevel(OSLogLevel.warn);
      }
      OneSignal.initialize(appId);
      OneSignal.Notifications.addClickListener(_handleNotificationClick);
      OneSignal.Notifications.addForegroundWillDisplayListener(
        _handleForegroundNotification,
      );
    } catch (e) {
      _initialized = false;
      if (kDebugMode) debugPrint('[onesignal] init failed: $e');
    }
  }

  void _handleForegroundNotification(OSNotificationWillDisplayEvent event) {
    final notification = event.notification;
    final data = notification.additionalData;
    final type = data?['type']?.toString().trim();
    final rawConvId = data?['conversationId'];
    final conversationId = rawConvId is String ? rawConvId.trim() : '';

    if (type != 'message' && conversationId.isEmpty) {
      // Non-chat push: let OneSignal display it normally.
      return;
    }

    final handler = _onForegroundMessage;
    if (handler == null) {
      // Home is not mounted yet (e.g. Login screen): let OneSignal display the
      // standard notification instead of dropping it silently.
      return;
    }

    // Prevent OneSignal from rendering a duplicate OS tray alert; the app
    // displays its own WhatsApp-style heads-up banner with sound.
    event.preventDefault();

    final title = (notification.title ?? '').trim();
    final body = (notification.body ?? '').trim();
    final messageId = data?['messageId']?.toString().trim();
    final avatarUrl = data?['avatarUrl']?.toString().trim();

    if (!shouldDisplayMessageNotification(
      conversationId: conversationId,
      body: body,
      messageId: messageId,
    )) {
      return;
    }

    handler(
      PushChatMessage(
        conversationId: conversationId,
        title: title.isNotEmpty ? title : 'New message',
        body: body,
        messageId: (messageId != null && messageId.isNotEmpty)
            ? messageId
            : null,
        avatarUrl: (avatarUrl != null && avatarUrl.isNotEmpty)
            ? avatarUrl
            : null,
      ),
    );
  }

  void _handleNotificationClick(OSNotificationClickEvent event) {
    final data = event.notification.additionalData;
    if (data == null) return;
    if (data['type'] != 'message') return;
    final rawId = data['conversationId'];
    final conversationId = rawId is String ? rawId.trim() : '';
    if (conversationId.isEmpty) return;

    final handler = _onMessagePushTap;
    if (handler != null) {
      handler(conversationId);
    } else {
      _pendingConversationId = conversationId;
    }
  }

  /// Tracks the conversation currently open on screen so incoming banners &
  /// chimes are suppressed while the user is actively reading that chat.
  void setActiveConversation(String conversationId) {
    final id = conversationId.trim();
    if (id.isEmpty) return;
    _activeConversationId = id;
  }

  /// Clears active conversation tracking when leaving `ChatDetailsScreen`.
  void clearActiveConversation(String conversationId) {
    if (_activeConversationId == conversationId.trim()) {
      _activeConversationId = null;
    }
  }

  /// Returns `true` if a foreground notification should be shown, and marks
  /// it as seen so the matching duplicate from Socket or OneSignal is dropped.
  ///
  /// Returns `false` if:
  /// - the user is currently viewing [conversationId],
  /// - [messageId] was already displayed recently (within 60s), or
  /// - the same `conversationId` + normalized [body] was displayed recently
  ///   (within 15s).
  bool shouldDisplayMessageNotification({
    required String conversationId,
    required String body,
    String? messageId,
    DateTime? now,
  }) {
    final conv = conversationId.trim();
    final ts = now ?? DateTime.now();
    _pruneDedupCaches(ts);

    if (conv.isNotEmpty && _activeConversationId == conv) {
      return false;
    }

    final id = messageId?.trim() ?? '';
    if (id.isNotEmpty && _seenMessageIds.containsKey(id)) {
      return false;
    }

    final normalizedBody = body.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    final fingerprint = '$conv|$normalizedBody';
    if (conv.isNotEmpty && _seenFingerprints.containsKey(fingerprint)) {
      return false;
    }

    if (id.isNotEmpty) {
      _seenMessageIds[id] = ts;
    }
    if (conv.isNotEmpty) {
      _seenFingerprints[fingerprint] = ts;
    }
    return true;
  }

  void _pruneDedupCaches(DateTime now) {
    _seenMessageIds.removeWhere((_, seenAt) => now.difference(seenAt) > _idDedupTtl);
    _seenFingerprints.removeWhere(
      (_, seenAt) => now.difference(seenAt) > _fingerprintDedupTtl,
    );
    if (_seenMessageIds.length > _maxDedupEntries) {
      _seenMessageIds.clear();
    }
    if (_seenFingerprints.length > _maxDedupEntries) {
      _seenFingerprints.clear();
    }
  }

  @visibleForTesting
  void resetDedupForTesting() {
    _seenMessageIds.clear();
    _seenFingerprints.clear();
    _activeConversationId = null;
  }

  /// Requests OS notification permission (Android 13+ and iOS; auto-granted on
  /// Android 12 and below).
  Future<void> requestPermission() async {
    if (!_supported || !_initialized) return;
    try {
      await OneSignal.Notifications.requestPermission(true);
    } catch (e) {
      if (kDebugMode) debugPrint('[onesignal] requestPermission failed: $e');
    }
  }

  /// Links this device to the logged-in user's backend `_id` (including guest
  /// accounts). Call on every app start when already logged in as well as
  /// right after login.
  void login(String? userId) {
    if (!_supported || !_initialized) return;
    final id = userId?.trim() ?? '';
    if (id.isEmpty) return;
    try {
      OneSignal.login(id);
      if (kDebugMode) debugPrint('[onesignal] login externalId=$id');
    } catch (e) {
      if (kDebugMode) debugPrint('[onesignal] login failed: $e');
    }
  }

  /// Unlinks this device on logout / account deletion so the previous
  /// account's pushes stop arriving here.
  void logout() {
    _pendingConversationId = null;
    _activeConversationId = null;
    _seenMessageIds.clear();
    _seenFingerprints.clear();
    if (!_supported || !_initialized) return;
    try {
      OneSignal.logout();
      if (kDebugMode) debugPrint('[onesignal] logout');
    } catch (e) {
      if (kDebugMode) debugPrint('[onesignal] logout failed: $e');
    }
  }

  /// Attaches the Home chat navigation handler and immediately flushes any
  /// cold-start push tap received before Home finished mounting.
  void attachChatTapHandler(void Function(String conversationId) handler) {
    _onMessagePushTap = handler;
    final pending = _pendingConversationId;
    if (pending != null && pending.isNotEmpty) {
      _pendingConversationId = null;
      handler(pending);
    }
  }

  /// Detaches the Home chat navigation handler when Home disposes.
  void detachChatTapHandler() {
    _onMessagePushTap = null;
  }

  /// Attaches the Home foreground banner handler for OneSignal chat pushes.
  void attachForegroundHandler(void Function(PushChatMessage message) handler) {
    _onForegroundMessage = handler;
  }

  /// Detaches the foreground banner handler when Home disposes.
  void detachForegroundHandler() {
    _onForegroundMessage = null;
  }
}
