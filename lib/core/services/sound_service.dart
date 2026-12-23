import 'package:flutter/services.dart';

/// Plays the incoming-call ringtone and incoming-message notification tone
/// using platform audio & ringer-mode settings.
abstract class SoundService {
  const SoundService();

  /// Starts looping the device's incoming call ringtone (and vibration).
  Future<void> startRingtone();

  /// Stops any currently playing incoming call ringtone (and vibration).
  Future<void> stopRingtone();

  /// Plays a short system notification tone for incoming messages / alerts.
  Future<void> playNotificationTone();
}

/// [SoundService] backed by native Android / iOS platform APIs over a
/// `MethodChannel`, falling back to no-op cleanly if unavailable (e.g. tests).
class PlatformSoundService implements SoundService {
  const PlatformSoundService();

  static const MethodChannel _channel = MethodChannel(
    'com.crushcall.partner/sound',
  );

  @override
  Future<void> startRingtone() => _invoke('startRingtone');

  @override
  Future<void> stopRingtone() => _invoke('stopRingtone');

  @override
  Future<void> playNotificationTone() => _invoke('playNotificationTone');

  Future<void> _invoke(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // Running in unit/widget tests or unsupported embedders.
    } on PlatformException {
      // Audio playback must never break call or chat flows.
    }
  }
}
