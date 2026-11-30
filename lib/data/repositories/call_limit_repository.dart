import 'package:shared_preferences/shared_preferences.dart';

/// How many video calls the user accepted today, saved on the device so the
/// limit holds when the app is killed and reopened. A new calendar day
/// (device local time) starts again from 0.
class CallLimitRepository {
  CallLimitRepository({
    required SharedPreferences prefs,
    DateTime Function()? now,
  }) : _prefs = prefs,
       _now = now ?? DateTime.now;

  /// Accepted video calls allowed per day.
  static const int dailyLimit = 3;

  static const String _dateKey = 'accepted_calls_date';
  static const String _countKey = 'accepted_calls_count';

  final SharedPreferences _prefs;
  final DateTime Function() _now;

  String _today() {
    final d = _now();
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  /// Video calls accepted today (0 if the last one was on an earlier day).
  int get acceptedToday => _prefs.getString(_dateKey) == _today()
      ? (_prefs.getInt(_countKey) ?? 0)
      : 0;

  /// Whether one more video call may be accepted today.
  bool get canAcceptToday => acceptedToday < dailyLimit;

  /// Counts one accepted video call for today.
  Future<void> recordAccepted() async {
    // Read and update the cached values before any await, so two quick
    // calls can never both read the same old count.
    final count = acceptedToday + 1;
    final date = _today();
    await Future.wait([
      _prefs.setString(_dateKey, date),
      _prefs.setInt(_countKey, count),
    ]);
  }
}
