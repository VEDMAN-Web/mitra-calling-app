class Formatters {
  Formatters._();

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// 500 → "💎500", 12.5 → "💎12.50" (diamond replaces the ₹ symbol).
  static String rupees(num amount) => amount == amount.roundToDouble()
      ? '💎${amount.round()}'
      : '💎${amount.toStringAsFixed(2)}';

  /// 12550 paise → "💎125.50".
  static String paise(int paise) => rupees(paise / 100);

  /// 500 → "₹500", 12.5 → "₹12.50".
  static String inr(num amount) => amount == amount.roundToDouble()
      ? '₹${amount.round()}'
      : '₹${amount.toStringAsFixed(2)}';

  /// 12550 paise → "₹125.50", 50000 paise → "₹500".
  static String inrPaise(int paise) => inr(paise / 100);

  /// 120 → "💎120".
  static String diamonds(int amount) => '💎$amount';

  /// "2026-11-22", the API's date query format.
  static String apiDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// "now", "5m", "3h", "2d", or "22 Nov 2026" for older dates.
  static String relative(DateTime d, {DateTime? now}) {
    final diff = (now ?? DateTime.now()).difference(d);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m';
    if (diff.inDays < 1) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return date(d);
  }

  /// "Today, 10:26 PM" or "22 Nov 2026, 10:26 PM".
  static String dateTime(DateTime d, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final sameDay = d.year == n.year && d.month == n.month && d.day == n.day;
    return '${sameDay ? 'Today' : date(d)}, ${time(d)}';
  }

  /// 325 seconds → "5m 25s"; 3700 → "1h 1m".
  static String talkTime(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m ${s}s';
  }

  /// "22 Nov 2026".
  static String date(DateTime d) =>
      '${d.day} ${_months[d.month - 1]} ${d.year}';

  /// "10:26 PM".
  static String time(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  /// 324 seconds → "05:24".
  static String duration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
