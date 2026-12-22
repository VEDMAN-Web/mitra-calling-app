import 'package:shared_preferences/shared_preferences.dart';

/// Tracks the one free 30-second video call for newly registered users across
/// both outgoing calls (Discover / Profile Details / Reels) and accepted incoming
/// calls. Consumed only once a call successfully connects/starts playing, and
/// persisted on the device so it cannot be re-claimed across restarts,
/// navigation, rebuilds, rejections, or repeat taps.
class FreeCallRepository {
  FreeCallRepository({required SharedPreferences prefs}) : _prefs = prefs;

  static const String _usedKey = 'free_call_used';

  /// Older builds gave the Call icon its own free video under this key; an
  /// install that already used it has had its free call.
  static const String _legacyVideoUsedKey = 'free_discover_video_used';

  /// Set when a user registers as a new account so existing/returning users
  /// and unregistered test sessions keep normal eligibility enforcement.
  static const String _eligibleKey = 'free_call_eligible';
  static const String _eligibleUserKey = 'free_call_eligible_user';
  static const String _usedUsersKey = 'free_call_used_users';

  final SharedPreferences _prefs;
  bool _consumedInMemory = false;

  String? get _currentUserId => _prefs.getString('auth_user_id');

  bool _isUserUsed(String? userId) {
    if (userId == null || userId.isEmpty) return false;
    final used = _prefs.getStringList(_usedUsersKey);
    return used != null && used.contains(userId);
  }

  /// Whether the free first video call was already used (anywhere).
  bool get isFreeCallUsed =>
      _consumedInMemory ||
      (_prefs.getBool(_usedKey) ?? false) ||
      (_prefs.getBool(_legacyVideoUsedKey) ?? false) ||
      _isUserUsed(_currentUserId);

  /// Whether the current newly registered user still has their one free
  /// 30-second video call available.
  bool get hasAvailableFreeCall {
    if (_consumedInMemory) return false;
    if (!(_prefs.getBool(_eligibleKey) ?? false)) return false;
    final uid = _currentUserId;
    final eligibleUid = _prefs.getString(_eligibleUserKey);
    if (eligibleUid != null &&
        eligibleUid.isNotEmpty &&
        uid != null &&
        uid.isNotEmpty &&
        eligibleUid != uid) {
      return false;
    }
    return !isFreeCallUsed;
  }

  /// Grants the first free call upon new user registration, unless this
  /// user or device has already used its one free call.
  Future<void> markNewlyRegistered({String? userId, bool isGuest = true}) async {
    if (isFreeCallUsed || _isUserUsed(userId)) {
      await _prefs.setBool(_eligibleKey, false);
      return;
    }
    final uid = userId ?? _currentUserId;
    _consumedInMemory = false;
    await _prefs.setBool(_eligibleKey, true);
    if (uid != null && uid.isNotEmpty) {
      await _prefs.setString(_eligibleUserKey, uid);
    }
  }

  /// Synchronizes eligibility with the server's `user.freeCallAvailable` flag
  /// from auth or `GET /api/users/me`. Never resets device-level consumption
  /// ([isFreeCallUsed]) so logout/re-register on the same device cannot claim a
  /// second free call.
  Future<void> syncWithServer({
    required bool freeCallAvailable,
    String? userId,
    bool isGuest = true,
  }) async {
    if (!freeCallAvailable || isFreeCallUsed || _isUserUsed(userId)) {
      return;
    }
    await markNewlyRegistered(userId: userId, isGuest: isGuest);
  }

  /// Clears eligibility when a returning (non-new) user signs in.
  Future<void> clearEligibility() => _prefs.setBool(_eligibleKey, false);

  /// Marks the free call as consumed immediately in memory and on disk.
  Future<void> markFreeCallUsed({String? userId}) async {
    _consumedInMemory = true;
    await _prefs.setBool(_usedKey, true);
    await _prefs.setBool(_eligibleKey, false);
    final uid = userId ?? _currentUserId;
    if (uid != null && uid.isNotEmpty) {
      final existing = _prefs.getStringList(_usedUsersKey) ?? const [];
      if (!existing.contains(uid)) {
        await _prefs.setStringList(_usedUsersKey, [...existing, uid]);
      }
    }
  }
}
