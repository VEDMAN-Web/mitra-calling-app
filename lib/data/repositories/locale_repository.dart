import 'package:shared_preferences/shared_preferences.dart';

import '../../core/localization/app_language.dart';

/// Persists the user's chosen app language, so it survives app restarts.
class LocaleRepository {
  LocaleRepository({required SharedPreferences prefs}) : _prefs = prefs;

  final SharedPreferences _prefs;

  static const _key = 'app_language';

  /// The saved language, or English if none was ever chosen.
  AppLanguage load() => AppLanguage.fromCode(_prefs.getString(_key));

  Future<void> save(AppLanguage language) =>
      _prefs.setString(_key, language.code);
}
