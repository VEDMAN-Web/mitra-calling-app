import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../data/models/profile_model.dart';

/// One fake chat message: who "sent" it and the text.
typedef FakeMessage = ({ProfileModel partner, String message});

/// Posts the fake chat messages as system notifications while the app is
/// in the background. Wrapped so tests can fake it.
abstract class BackgroundMessageScheduler {
  /// Replaces any pending messages with [messages], the first one
  /// [interval] from now and each next one [interval] later. Completes with
  /// whether they will be shown (false: notifications not allowed).
  Future<bool> schedule(List<FakeMessage> messages, Duration interval);

  /// Removes all pending messages (shown ones stay in the tray).
  Future<void> cancel();
}

/// [BackgroundMessageScheduler] on the device's own notification scheduler
/// (`flutter_local_notifications`), which posts them even while the app is
/// suspended (iOS) or frozen (Android). Platform rules apply:
///
/// - Nothing is ever requested from the user. Android: notifications are
///   only scheduled when they are allowed (always below Android 13; from
///   Android 13 only if the user allowed them). iOS: only when allowed, or
///   "provisional" (delivered quietly to Notification Center), which iOS
///   grants without a prompt.
/// - Android delivers them on time only with exact alarms (granted by
///   default below Android 13); otherwise Android may delay or group them.
/// - iOS keeps at most 64 pending notifications per app.
///
/// Every failure is ignored: notifications must never break the app.
class MessageNotificationService implements BackgroundMessageScheduler {
  MessageNotificationService({
    FlutterLocalNotificationsPlugin? plugin,
    this.onTap,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final void Function(ProfileModel partner)? onTap;

  /// Notification ids used for the fake messages (never shared).
  static const int firstId = 47000;
  static const int maxPending = 60;

  static const _channelId = 'partner_messages_v2';
  static const _channelName = 'Chat Messages';

  Future<bool>? _ready;

  /// Bumped by every [schedule] and [cancel]; a schedule that was
  /// superseded stops instead of adding more.
  int _generation = 0;

  /// Runs the platform calls one after another.
  Future<void> _queue = Future.value();

  Future<bool> _init() => _ready ??= () async {
    try {
      final ok = await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          // No permission prompt from here (the app's own permissions
          // sheet asks once at the start).
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: _onNotificationResponse,
      );
      return ok ?? false;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
      return false;
    }
  }();

  Future<void> _serial(Future<void> Function() task) {
    final next = _queue.then((_) => task()).catchError((Object e) {
      debugPrint('Message notifications failed: $e');
    });
    _queue = next;
    return next;
  }

  @override
  Future<bool> schedule(List<FakeMessage> messages, Duration interval) {
    final generation = ++_generation;
    final start = DateTime.now();
    var accepted = false;
    return _serial(() async {
      await _cancelPending();
      if (generation != _generation || messages.isEmpty) return;
      if (!await _init() || !await _allowed()) return;
      accepted = true;
      final mode = await _androidScheduleMode();
      var i = 0;
      for (final m in messages.take(maxPending)) {
        if (generation != _generation) return;
        i++;
        final at = start.add(interval * i);
        // The app may have spent a moment getting here: skip past slots.
        if (!at.isAfter(DateTime.now())) continue;
        await _scheduleOne(
          firstId + i - 1,
          m,
          tz.TZDateTime.from(at, tz.UTC),
          mode,
        );
      }
    }).then((_) => accepted);
  }

  @override
  Future<void> cancel() {
    ++_generation;
    return _serial(_cancelPending);
  }

  Future<void> _cancelPending() async {
    // Also clears what a previous run left pending (e.g. the app was
    // killed while in the background).
    if (!await _init()) return;
    for (var id = firstId; id < firstId + maxPending; id++) {
      try {
        await _plugin.cancel(id);
      } catch (_) {}
    }
  }

  /// Whether the user's settings let this app post notifications. Never
  /// shows a prompt.
  Future<bool> _allowed() async {
    try {
      if (Platform.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        return await android?.areNotificationsEnabled() ?? false;
      }
      if (Platform.isIOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        if (ios == null) return false;
        final options = await ios.checkPermissions();
        if (options?.isEnabled ?? false) return true;
        // Not decided yet: provisional delivery needs no prompt (quiet,
        // Notification Center only). Denied stays denied.
        return await ios.requestPermissions(provisional: true) ?? false;
      }
    } catch (_) {}
    return false;
  }

  Future<AndroidScheduleMode> _androidScheduleMode() async {
    if (!Platform.isAndroid) return AndroidScheduleMode.exactAllowWhileIdle;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (await android?.canScheduleExactNotifications() ?? false) {
        return AndroidScheduleMode.exactAllowWhileIdle;
      }
    } catch (_) {}
    // No exact alarms allowed: Android picks the moment (may be later).
    return AndroidScheduleMode.inexactAllowWhileIdle;
  }

  Future<void> _scheduleOne(
    int id,
    FakeMessage m,
    tz.TZDateTime at,
    AndroidScheduleMode mode,
  ) async {
    final photo = await _photo(m.partner, id);
    Future<void> send({required bool withPhoto}) => _plugin.zonedSchedule(
      id,
      m.partner.name,
      m.message,
      at,
      androidScheduleMode: mode,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'New chat messages',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound('message_tone'),
          enableVibration: true,
          audioAttributesUsage: AudioAttributesUsage.notification,
          category: AndroidNotificationCategory.message,
          largeIcon: withPhoto && photo != null
              ? FilePathAndroidBitmap(photo)
              : null,
        ),
        iOS: DarwinNotificationDetails(
          threadIdentifier: _channelId,
          presentAlert: true,
          presentSound: true,
          presentBanner: true,
          presentList: true,
          attachments: withPhoto && photo != null
              ? [DarwinNotificationAttachment(photo)]
              : null,
        ),
      ),
      payload: jsonEncode({
        'id': m.partner.id,
        'name': m.partner.name,
        'avatarUrl': m.partner.avatarUrl,
        'selfieImageUrl': m.partner.selfieImageUrl,
      }),
    );
    try {
      await send(withPhoto: true);
    } catch (_) {
      // e.g. iOS refused the image format: send it without the photo.
      if (photo != null) await send(withPhoto: false);
    }
  }

  /// The partner's photo as a local file (downloaded once per partner).
  /// iOS moves an attachment's file away, so each notification gets its
  /// own copy there.
  Future<String?> _photo(ProfileModel partner, int id) async {
    final url = partner.imageUrl;
    if (url == null || partner.id.isEmpty) return null;
    try {
      final dir = Directory('${Directory.systemTemp.path}/message_photos');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final safeId = partner.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final file = File('${dir.path}/$safeId.jpg');
      if (!file.existsSync() || file.lengthSync() == 0) {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 8);
        try {
          final request = await client.getUrl(Uri.parse(url));
          final response = await request.close().timeout(
            const Duration(seconds: 10),
          );
          if (response.statusCode != 200) return null;
          final bytes = await consolidateHttpClientResponseBytes(response);
          await file.writeAsBytes(bytes, flush: true);
        } finally {
          client.close(force: true);
        }
      }
      if (!Platform.isIOS) return file.path;
      final copy = File('${dir.path}/${safeId}_$id.jpg');
      await file.copy(copy.path);
      return copy.path;
    } catch (_) {
      return null;
    }
  }

  void _onNotificationResponse(NotificationResponse response) {
    final handler = onTap;
    final raw = response.payload;
    if (handler == null || raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final partner = ProfileModel.fromJson(Map<String, dynamic>.from(decoded));
      if (partner.id.isNotEmpty) handler(partner);
    } catch (_) {}
  }
}
