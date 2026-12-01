import 'package:shared_preferences/shared_preferences.dart';

/// The one free video call a new install gets, for the whole app: the
/// first video call that connects (an accepted incoming call, or a call
/// from the Call icon on Discover or Profile Details) is free and shows no
/// Reward or Diamond dialog; every later call follows the normal flow.
/// Saved on the device so it is not given again after the app is killed
/// and reopened. Declined or missed calls do not use it.
class FreeCallRepository {
  FreeCallRepository({required SharedPreferences prefs}) : _prefs = prefs;

  static const String _usedKey = 'free_call_used';

  /// Older builds gave the Call icon its own free video under this key; an
  /// install that already used it has had its free call.
  static const String _legacyVideoUsedKey = 'free_discover_video_used';

  final SharedPreferences _prefs;

  /// Whether the free first video call was already used (anywhere).
  bool get isFreeCallUsed =>
      (_prefs.getBool(_usedKey) ?? false) ||
      (_prefs.getBool(_legacyVideoUsedKey) ?? false);

  /// Marks the free call as used. The cached value changes at once (before
  /// the disk write finishes), so a quick second tap or Accept already sees
  /// it.
  Future<void> markFreeCallUsed() => _prefs.setBool(_usedKey, true);
}
