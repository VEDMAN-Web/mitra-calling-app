import 'dart:async';

/// Times the automatic incoming recorded-video calls.
///
/// The first call comes [firstDelay] after [start]; every later one
/// [nextDelay] after [start] runs again, i.e. once the last call is over.
/// They keep coming for as long as the app is in use.
///
/// [cancel] pauses (another call, a pop-up, Reels, app in the background);
/// the next [start] counts its full delay again.
class RecordedCallScheduler {
  RecordedCallScheduler({
    required this.onDue,
    this.firstDelay = const Duration(seconds: 7),
    this.nextDelay = const Duration(seconds: 10),
  });

  /// A call is due. Returns `true` if it rang; `false` (nobody free to call)
  /// tries again after the same delay.
  final bool Function() onDue;
  final Duration firstDelay;
  final Duration nextDelay;

  bool _rangBefore = false;
  Timer? _timer;
  bool _disposed = false;

  /// Whether a timer is currently counting down.
  bool get isRunning => _timer != null;

  void start() {
    if (_disposed || _timer != null) return;
    _timer = Timer(_rangBefore ? nextDelay : firstDelay, () {
      _timer = null;
      if (_disposed) return;
      if (onDue()) {
        _rangBefore = true;
      } else {
        start();
      }
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    cancel();
    _disposed = true;
  }
}
