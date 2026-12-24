import 'package:shared_preferences/shared_preferences.dart';

/// Counts the free video calls of a newly registered user: [limit] calls of
/// [callSeconds] each, across outgoing calls (Discover / Profile Details /
/// Reels) and accepted incoming ones. A call counts once it really connects.
///
/// The count is kept on the device, so it cannot be claimed again by logging
/// out and starting over. The server keeps its own count and has the last
/// word: see [clearEligibility].
class FreeCallRepository {
  FreeCallRepository({required SharedPreferences prefs}) : _prefs = prefs;

  /// How many free calls a new user gets.
  static const int limit = 3;

  /// How long each of them lasts.
  static const int callSeconds = 20;

  static const String _countKey = 'free_calls_used_count';

  /// Builds before 1.0.8 gave one free call and kept only a flag; it counts
  /// as one used call.
  static const String _usedKey = 'free_call_used';
  static const String _legacyVideoUsedKey = 'free_discover_video_used';

  /// Set when a user registers as a new account so existing/returning users
  /// and unregistered test sessions keep normal eligibility enforcement.
  static const String _eligibleKey = 'free_call_eligible';
  static const String _eligibleUserKey = 'free_call_eligible_user';

  final SharedPreferences _prefs;

  /// The call now on has been counted. The server and the video both report
  /// a free call's start, so without this it would count twice.
  bool _countedThisCall = false;

  String? get _currentUserId => _prefs.getString('auth_user_id');

  /// Free calls already used on this device.
  int get usedCount =>
      _prefs.getInt(_countKey) ??
      ((_prefs.getBool(_usedKey) ?? false) ||
              (_prefs.getBool(_legacyVideoUsedKey) ?? false)
          ? 1
          : 0);

  /// Whether every free call was already used.
  bool get isFreeCallUsed => usedCount >= limit;

  /// Whether the current newly registered user still has a free call.
  bool get hasAvailableFreeCall {
    if (isFreeCallUsed || !(_prefs.getBool(_eligibleKey) ?? false)) {
      return false;
    }
    final uid = _currentUserId;
    final eligibleUid = _prefs.getString(_eligibleUserKey);
    return eligibleUid == null ||
        eligibleUid.isEmpty ||
        uid == null ||
        uid.isEmpty ||
        eligibleUid == uid;
  }

  /// Grants the free calls upon new user registration, unless this device
  /// has already used them.
  Future<void> markNewlyRegistered({String? userId, bool isGuest = true}) async {
    if (isFreeCallUsed) return clearEligibility();
    final uid = userId ?? _currentUserId;
    await _prefs.setBool(_eligibleKey, true);
    if (uid != null && uid.isNotEmpty) {
      await _prefs.setString(_eligibleUserKey, uid);
    }
  }

  /// Synchronizes eligibility with the server's `user.freeCallAvailable` flag
  /// from auth or `GET /api/users/me`.
  Future<void> syncWithServer({
    required bool freeCallAvailable,
    String? userId,
    bool isGuest = true,
  }) async {
    if (!freeCallAvailable || isFreeCallUsed) return;
    await markNewlyRegistered(userId: userId, isGuest: isGuest);
  }

  /// No free call left for this user: a returning user signed in, or the
  /// server says so.
  Future<void> clearEligibility() => _prefs.setBool(_eligibleKey, false);

  /// A new call begins: the next [markFreeCallUsed] counts again.
  void callStarting() => _countedThisCall = false;

  /// The free call connected: one less left.
  Future<void> markFreeCallUsed({String? userId}) async {
    if (_countedThisCall) return;
    _countedThisCall = true;
    final used = usedCount + 1;
    await _prefs.setInt(_countKey, used);
    if (used >= limit) await clearEligibility();
  }
}
