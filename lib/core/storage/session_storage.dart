import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Persists the partner's auth token and profile between app launches.
///
/// The token is mirrored in memory so the API interceptor can read it
/// synchronously on every request.
class SessionStorage {
  SessionStorage._(this._prefs) : _token = _prefs.getString(_tokenKey);

  static const String _tokenKey = 'auth_token';
  static const String _partnerKey = 'partner_json';
  static const String _homeTourPrefix = 'home_tour_seen';

  static String homeTourKey(String? partnerId) {
    final id = partnerId?.trim();
    return (id == null || id.isEmpty) ? _homeTourPrefix : '${_homeTourPrefix}_$id';
  }

  /// Whether the first-time Home screen spotlight tour has been dismissed.
  bool hasSeenHomeTour([String? partnerId]) =>
      _prefs.getBool(homeTourKey(partnerId)) ?? false;

  /// Remembers that the partner completed or skipped the Home spotlight tour.
  Future<void> markHomeTourSeen([String? partnerId]) =>
      _prefs.setBool(homeTourKey(partnerId), true);

  final SharedPreferences _prefs;
  String? _token;

  static Future<SessionStorage> create() async =>
      SessionStorage._(await SharedPreferences.getInstance());

  String? get token => _token;

  bool get hasSession => _token != null && _token!.isNotEmpty;

  Future<void> saveToken(String token) async {
    _token = token;
    await _prefs.setString(_tokenKey, token);
  }

  /// Last known partner JSON, used to route offline on app start.
  Map<String, dynamic>? get partnerJson {
    final raw = _prefs.getString(_partnerKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> savePartnerJson(Map<String, dynamic> json) =>
      _prefs.setString(_partnerKey, jsonEncode(json));

  Future<void> clear() async {
    _token = null;
    await _prefs.remove(_tokenKey);
    await _prefs.remove(_partnerKey);
  }
}
