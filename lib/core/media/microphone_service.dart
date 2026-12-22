import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

/// The device microphone for calls. While [start]ed the mic is really open
/// (the OS shows its "microphone in use" indicator) and [level] reports the
/// live input loudness (0..1); [stop] closes it. Wrapped so tests can fake it.
class MicrophoneService {
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _subscription;
  final ValueNotifier<double> level = ValueNotifier(0);

  bool get isOpen => _subscription != null;

  /// Opens the microphone. Returns false if it could not be opened.
  Future<bool> start() async {
    if (isOpen) return true;
    try {
      final recorder = _recorder ??= AudioRecorder();
      if (!await recorder.hasPermission(request: false)) return false;
      // Use standard MIC capture without VOICE_COMMUNICATION echoCancel /
      // noiseSuppress so Android's VoIP audio path does not suppress or duck
      // fake-call VideoPlayer media playback.
      final stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          echoCancel: false,
          noiseSuppress: false,
        ),
      );
      _subscription = stream.listen(_onAudio);
      return true;
    } catch (e) {
      debugPrint('Microphone failed to open: $e');
      return false;
    }
  }

  /// Loudness of a chunk of 16-bit PCM audio, scaled to 0..1.
  void _onAudio(Uint8List bytes) {
    // ByteData reads at any offset: the chunk may start at an odd byte,
    // where an Int16List view would throw.
    final data = ByteData.sublistView(bytes);
    final count = bytes.lengthInBytes ~/ 2;
    if (count == 0) return;
    var sum = 0.0;
    for (var i = 0; i < count; i++) {
      final s = data.getInt16(i * 2, Endian.little);
      sum += s * s;
    }
    final rms = math.sqrt(sum / count) / 32768;
    // Speech sits around 0.01-0.2 RMS; spread that over the meter.
    level.value = (rms * 6).clamp(0.0, 1.0);
  }

  /// Closes the microphone (the OS indicator goes away).
  Future<void> stop() async {
    final subscription = _subscription;
    _subscription = null;
    level.value = 0;
    await subscription?.cancel();
    try {
      await _recorder?.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    final recorder = _recorder;
    _recorder = null;
    try {
      await recorder?.dispose();
    } catch (_) {}
    level.dispose();
  }
}
