/// Null-safe readers for loosely typed API JSON.
class Json {
  Json._();

  static Map<String, dynamic> map(Object? v) =>
      v is Map ? v.map((k, val) => MapEntry('$k', val)) : <String, dynamic>{};

  static List<dynamic> list(Object? v) => v is List ? v : const [];

  /// First non-null value among [keys].
  static Object? pick(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value != null) return value;
    }
    return null;
  }

  static String? string(Object? v) {
    if (v == null) return null;
    if (v is String) return v;
    if (v is num || v is bool) return '$v';
    return null;
  }

  static num? number(Object? v) {
    if (v is num) return v;
    if (v is String) return num.tryParse(v);
    return null;
  }

  static int? integer(Object? v) => number(v)?.round();

  static bool boolean(Object? v, {bool fallback = false}) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v.toLowerCase() == 'true';
    return fallback;
  }

  static DateTime? date(Object? v) {
    final s = string(v);
    return s == null ? null : DateTime.tryParse(s)?.toLocal();
  }

  static List<String> strings(Object? v) =>
      list(v).map(string).whereType<String>().toList();

  /// Reads an id that may be a string or a populated `{_id: ...}` object.
  static String id(Object? v) {
    if (v is Map) return string(v['_id'] ?? v['id']) ?? '';
    return string(v) ?? '';
  }
}
