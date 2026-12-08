import 'package:flutter/material.dart';

/// The app's supported display languages.
enum AppLanguage {
  en('en', 'English'),
  hi('hi', 'हिन्दी');

  const AppLanguage(this.code, this.nativeName);

  /// BCP-47 language code, also used as the SharedPreferences value.
  final String code;

  /// This language's own name, as shown in the language picker.
  final String nativeName;

  Locale get locale => Locale(code);

  static AppLanguage fromCode(String? code) => switch (code) {
    'hi' => AppLanguage.hi,
    _ => AppLanguage.en,
  };
}
