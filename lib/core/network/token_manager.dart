import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/repositories/free_call_repository.dart';

/// Stores, reads and clears the saved login (token, user id, guest flag).
/// SharedPreferences lives on disk, so the login survives the app being
/// killed or swiped away.
class TokenManager {
  TokenManager(this._prefs);

  static const String _tokenKey = 'auth_token';
  static const String _userIdKey = 'auth_user_id';
  static const String _isGuestKey = 'auth_is_guest';

  final SharedPreferences _prefs;

  String? get token {
    final value = _prefs.getString(_tokenKey);
    return (value == null || value.isEmpty) ? null : value;
  }

  bool get hasToken => token != null;

  String? get userId => _prefs.getString(_userIdKey);

  /// Whether the saved login is a guest account (false if nothing saved).
  bool get isGuest => _prefs.getBool(_isGuestKey) ?? false;

  /// A token is saved and it has not expired. The expiry is read from the
  /// token itself (JWT `exp`); a token without one is left to the server to
  /// judge (a 401 then ends the session).
  bool get hasValidToken {
    final t = token;
    return t != null && !_isExpired(t);
  }

  Future<void> saveToken(String token) async {
    final saved = await _prefs.setString(_tokenKey, token);
    if (!saved) throw StateError('Unable to persist auth token');
  }

  /// Saves everything needed to stay logged in.
  /// When [isNewUser] is `true`, marks the account eligible for its single
  /// first free 30-second video call; when `false`, clears eligibility.
  Future<void> saveSession({
    required String token,
    required String userId,
    required bool isGuest,
    bool? isNewUser,
  }) async {
    await saveToken(token);
    await _prefs.setString(_userIdKey, userId);
    await _prefs.setBool(_isGuestKey, isGuest);
    if (isNewUser != null) {
      final freeCall = FreeCallRepository(prefs: _prefs);
      if (isNewUser) {
        await freeCall.markNewlyRegistered(userId: userId, isGuest: isGuest);
      } else {
        await freeCall.clearEligibility();
      }
    }
  }

  /// Removes the token and the other saved login data (logout / expired).
  Future<void> clearToken() async {
    await _prefs.remove(_tokenKey);
    await _prefs.remove(_userIdKey);
    await _prefs.remove(_isGuestKey);
  }

  static bool _isExpired(String token, {DateTime? now}) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return false;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      ) as Map<String, dynamic>;
      final exp = payload['exp'];
      if (exp is! num) return false;
      final expiry = DateTime.fromMillisecondsSinceEpoch(
        exp.toInt() * 1000,
        isUtc: true,
      );
      return !(now ?? DateTime.now().toUtc()).isBefore(expiry);
    } catch (_) {
      return false; // not a readable JWT: let the server decide
    }
  }
}
