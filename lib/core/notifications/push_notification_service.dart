import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

import '../network/api_config.dart';

/// Parsed chat push notification tap payload.
@immutable
class ChatPushTap {
  const ChatPushTap({required this.conversationId, this.senderName});

  final String conversationId;
  final String? senderName;

  @override
  bool operator ==(Object other) =>
      other is ChatPushTap &&
      other.conversationId == conversationId &&
      other.senderName == senderName;

  @override
  int get hashCode => Object.hash(conversationId, senderName);

  @override
  String toString() =>
      'ChatPushTap(conversationId: $conversationId, senderName: $senderName)';
}

/// Thin wrapper over the OneSignal SDK so tests can substitute a fake.
abstract class PushNotificationClient {
  void initialize(String appId);

  Future<bool> requestPermission();

  void login(String externalId);

  void logout();

  void addClickListener(void Function(ChatPushTap tap) onTap);
}

class _OneSignalClient implements PushNotificationClient {
  const _OneSignalClient();

  @override
  void initialize(String appId) {
    OneSignal.initialize(appId);
  }

  @override
  Future<bool> requestPermission() =>
      OneSignal.Notifications.requestPermission(true);

  @override
  void login(String externalId) {
    OneSignal.login(externalId);
  }

  @override
  void logout() {
    OneSignal.logout();
  }

  @override
  void addClickListener(void Function(ChatPushTap tap) onTap) {
    OneSignal.Notifications.addClickListener((event) {
      final tap = PushNotificationService.parseChatPushTap(
        event.notification.additionalData,
        title: event.notification.title,
      );
      if (tap != null) onTap(tap);
    });
  }
}

/// Manages OneSignal initialization, partner external ID registration,
/// permission prompting, and chat push tap routing.
///
/// Mirrors the pattern of `AnalyticsService` / `CrashReporter`: never throws,
/// safe on unsupported platforms and in widget tests where [init] is skipped.
class PushNotificationService {
  PushNotificationService({
    PushNotificationClient? client,
    bool? isSupportedPlatformOverride,
  }) : _client = client ?? const _OneSignalClient(),
       // ignore: prefer_initializing_formals
       _isSupportedPlatformOverride = isSupportedPlatformOverride;

  static PushNotificationService instance = PushNotificationService();

  @visibleForTesting
  static void resetInstanceForTest([PushNotificationService? service]) {
    instance = service ?? PushNotificationService();
  }

  final PushNotificationClient _client;
  final bool? _isSupportedPlatformOverride;
  final StreamController<ChatPushTap> _chatTaps =
      StreamController<ChatPushTap>.broadcast();

  bool _initialized = false;
  String? _loggedInPartnerId;
  ChatPushTap? _pendingChatTap;

  bool get isInitialized => _initialized;

  /// Stream of chat push taps received while the app is running (including
  /// cold-start taps). Consumers should call [consumePendingChatTap] before
  /// navigating so each tap is handled once.
  Stream<ChatPushTap> get chatTaps => _chatTaps.stream;

  /// Unhandled chat push tap waiting for the authenticated home shell to open.
  ChatPushTap? get pendingChatTap => _pendingChatTap;

  bool get _isSupportedPlatform {
    final override = _isSupportedPlatformOverride;
    if (override != null) return override;
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  /// Extracts a [ChatPushTap] from OneSignal `additionalData` when the push
  /// represents a chat message (`type: "message"`).
  static ChatPushTap? parseChatPushTap(
    Map<String, dynamic>? data, {
    String? title,
  }) {
    if (data == null) return null;
    if (data['type'] != 'message') return null;
    final conversationId = data['conversationId']?.toString().trim() ?? '';
    if (conversationId.isEmpty) return null;
    final rawTitle = title?.trim();
    final senderName =
        (rawTitle == null ||
            rawTitle.isEmpty ||
            rawTitle.toLowerCase() == 'new message')
        ? null
        : rawTitle;
    return ChatPushTap(conversationId: conversationId, senderName: senderName);
  }

  /// Initializes OneSignal once on app start and asks for notification
  /// permission without blocking startup.
  Future<void> init({
    String appId = ApiConfig.oneSignalAppId,
    bool promptPermission = true,
  }) async {
    final trimmed = appId.trim();
    if (_initialized || trimmed.isEmpty || !_isSupportedPlatform) return;
    try {
      _client.initialize(trimmed);
      _client.addClickListener(_handleChatTap);
      _initialized = true;
      if (promptPermission) {
        unawaited(_requestPermissionSafe());
      }
    } catch (e) {
      debugPrint('[onesignal] init failed: $e');
    }
  }

  Future<void> _requestPermissionSafe() async {
    try {
      await _client.requestPermission();
    } catch (e) {
      debugPrint('[onesignal] requestPermission failed: $e');
    }
  }

  /// Registers the partner's backend `_id` as the OneSignal external ID.
  ///
  /// Should be called after login and on every app start when already logged
  /// in. Redundant calls with the same id in one app session are skipped.
  void login(String? partnerId) {
    final id = partnerId?.trim() ?? '';
    if (id.isEmpty || !_initialized || _loggedInPartnerId == id) return;
    try {
      _client.login(id);
      _loggedInPartnerId = id;
    } catch (e) {
      debugPrint('[onesignal] login failed: $e');
    }
  }

  /// Clears the OneSignal external ID and drops any pending tap on logout or
  /// session expiry.
  void logout() {
    _loggedInPartnerId = null;
    _pendingChatTap = null;
    if (!_initialized) return;
    try {
      _client.logout();
    } catch (e) {
      debugPrint('[onesignal] logout failed: $e');
    }
  }

  /// Returns and clears the pending chat tap, if one is waiting.
  ChatPushTap? consumePendingChatTap() {
    final tap = _pendingChatTap;
    _pendingChatTap = null;
    return tap;
  }

  void _handleChatTap(ChatPushTap tap) {
    _pendingChatTap = tap;
    if (!_chatTaps.isClosed) _chatTaps.add(tap);
  }

  @visibleForTesting
  void simulateChatTap(ChatPushTap tap) => _handleChatTap(tap);

  void dispose() {
    _chatTaps.close();
  }
}
