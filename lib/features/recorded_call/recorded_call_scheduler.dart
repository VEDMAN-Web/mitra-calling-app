import 'dart:async';

/// Schedules the automatic incoming recorded-video calls for one sequence.
///
/// Sequence:
/// - 1st incoming call: 7 seconds after Discover loads.
/// - 2nd incoming call: 15 seconds after the 1st call is completed/declined.
/// - 3rd incoming call: 20 seconds after the 2nd call is completed/declined.
/// - Maximum 3 automatic incoming calls per sequence.
///
/// [cancel] pauses any active timer; [start] resumes the current pending delay.
/// Once all 3 calls complete, [dispose] cancels and locks the scheduler until
/// [reset] is called to start a fresh sequence.
class RecordedCallScheduler {
  RecordedCallScheduler({required this.onDue, this.delays = defaultDelays});

  static const List<Duration> defaultDelays = [
    Duration(seconds: 7),
    Duration(seconds: 15),
    Duration(seconds: 20),
  ];

  /// Called when a scheduled call is due. Returns `true` if an incoming call
  /// was actually shown (advances the sequence), or `false` if skipped.
  final bool Function() onDue;
  final List<Duration> delays;

  int _next = 0;
  Timer? _timer;
  bool _disposed = false;

  /// Number of automatic calls still remaining in the current sequence.
  int get remainingCount => (delays.length - _next).clamp(0, delays.length);

  /// Whether at least one automatic call is still pending in this sequence.
  bool get hasPending => !_disposed && _next < delays.length;

  /// Whether a timer is currently counting down.
  bool get isRunning => _timer != null;

  /// Whether [dispose] has been called on this sequence.
  bool get isDisposed => _disposed;

  /// Starts the countdown for the next pending call if none is running and
  /// calls remain in [delays].
  void start() {
    if (_disposed || _timer != null || _next >= delays.length) return;
    _timer = Timer(delays[_next], () {
      _timer = null;
      if (_disposed) return;
      if (onDue()) {
        _next++;
      }
    });
  }

  /// Cancels any active countdown timer without advancing the sequence.
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  /// Fully cancels and disposes the scheduler for the completed sequence.
  void dispose() {
    cancel();
    _disposed = true;
  }

  /// Resets the scheduler for a fresh sequence of up to 3 automatic calls.
  void reset() {
    cancel();
    _next = 0;
    _disposed = false;
  }
}
