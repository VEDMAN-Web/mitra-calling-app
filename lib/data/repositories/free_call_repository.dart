import 'package:shared_preferences/shared_preferences.dart';

/// The one free video call a new install gets, saved on the device so it is
/// not given again after the app is killed and reopened. Only an accepted
/// call uses it; declined or missed calls do not.
class FreeCallRepository {
  FreeCallRepository({required SharedPreferences prefs}) : _prefs = prefs;

  static const String _usedKey = 'free_call_used';
  static const String _videoUsedKey = 'free_discover_video_used';

  final SharedPreferences _prefs;

  /// Whether the free video call was already accepted.
  bool get isFreeCallUsed => _prefs.getBool(_usedKey) ?? false;

  /// Marks the free call as used. The cached value changes at once (before
  /// the disk write finishes), so a quick second Accept already sees it.
  Future<void> markFreeCallUsed() => _prefs.setBool(_usedKey, true);

  /// Whether the one free video from a Discover card's video icon was
  /// already watched (separate from the incoming-call free call).
  bool get isFreeVideoUsed => _prefs.getBool(_videoUsedKey) ?? false;

  /// Marks the free Discover video as watched; the cached value changes at
  /// once, so a quick second tap already sees it.
  Future<void> markFreeVideoUsed() => _prefs.setBool(_videoUsedKey, true);
}
