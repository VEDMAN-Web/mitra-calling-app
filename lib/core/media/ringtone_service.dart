import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Plays the incoming-call ringtone in a loop. Wrapped so tests can fake it.
///
/// [start] does nothing if it is already ringing, so the tone never doubles
/// up. Audio errors are swallowed: a missing sound must never break the app.
class RingtoneService {
  RingtoneService({AudioPlayer? player}) : _player = player;

  AudioPlayer? _player;
  bool _ringing = false;

  bool get isRinging => _ringing;

  Future<void> start() async {
    if (_ringing) return;
    _ringing = true;
    try {
      final player = _player ??= AudioPlayer();
      await player.setReleaseMode(ReleaseMode.loop);
      // Stopped while the player was getting ready.
      if (!_ringing) return;
      await player.play(AssetSource('audio/ringtone.wav'));
      if (!_ringing) await player.stop();
    } catch (e) {
      debugPrint('Ringtone failed: $e');
    }
  }

  Future<void> stop() async {
    _ringing = false;
    try {
      await _player?.stop();
    } catch (e) {
      debugPrint('Ringtone stop failed: $e');
    }
  }

  Future<void> dispose() async {
    _ringing = false;
    final player = _player;
    _player = null;
    try {
      await player?.dispose();
    } catch (_) {}
  }
}
