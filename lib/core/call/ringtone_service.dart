import 'package:audioplayers/audioplayers.dart';

/// Plays the incoming call ringtone (`assets/audio/ringtone.wav`) in a loop
/// and the short one-off tones: a foreground message
/// (`assets/audio/message_tone.wav`) and a sent gift
/// (`assets/audio/gift_sent.wav`).
///
/// All platform calls are guarded so missing audio channels (e.g. in unit /
/// widget tests) never throw.
class RingtoneService {
  RingtoneService._();

  static final RingtoneService instance = RingtoneService._();

  static const String _ringtoneAsset = 'audio/ringtone.wav';
  static const String _messageToneAsset = 'audio/message_tone.wav';
  static const String _giftToneAsset = 'audio/gift_sent.wav';

  AudioPlayer? _ringPlayer;
  AudioPlayer? _tonePlayer;
  int _ringGeneration = 0;
  bool _ringing = false;

  /// Starts looping the incoming call ringtone. Safe to call repeatedly.
  Future<void> start() async {
    if (_ringing) return;
    _ringing = true;
    final gen = ++_ringGeneration;
    try {
      final player = _ringPlayer ??= AudioPlayer(playerId: 'incoming_ringtone');
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.notificationRingtone,
            audioFocus: AndroidAudioFocus.gainTransient,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {AVAudioSessionOptions.mixWithOthers},
          ),
        ),
      );
      if (gen != _ringGeneration) return;
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(1.0);
      if (gen != _ringGeneration) return;
      await player.play(AssetSource(_ringtoneAsset));
      if (gen != _ringGeneration) {
        await player.stop();
      }
    } catch (_) {
      if (gen == _ringGeneration) _ringing = false;
    }
  }

  /// Stops the incoming call ringtone immediately. Safe to call when idle.
  Future<void> stop() async {
    _ringGeneration++;
    _ringing = false;
    final player = _ringPlayer;
    if (player == null) return;
    try {
      await player.stop();
    } catch (_) {}
  }

  /// Plays the short foreground message notification chime once.
  Future<void> playNotificationTone() => _playTone(_messageToneAsset);

  /// Plays the "gift sent" chime once. Gifts are only sent outside calls.
  Future<void> playGiftTone() => _playTone(_giftToneAsset);

  Future<void> _playTone(String asset) async {
    try {
      final player = _tonePlayer ??= AudioPlayer(playerId: 'message_tone');
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.notification,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {AVAudioSessionOptions.mixWithOthers},
          ),
        ),
      );
      await player.stop();
      await player.setReleaseMode(ReleaseMode.release);
      await player.setVolume(1.0);
      await player.play(AssetSource(asset));
    } catch (_) {}
  }
}
