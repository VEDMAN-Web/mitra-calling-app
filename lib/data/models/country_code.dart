import 'package:equatable/equatable.dart';

/// A selectable country for phone login, with its number rules.
class CountryCode extends Equatable {
  const CountryCode({
    required this.name,
    required this.flag,
    required this.dialCode,
    required this.length,
    required this.pattern,
    required this.groups,
  });

  final String name;
  final String flag;

  /// e.g. "+91".
  final String dialCode;

  /// Digits in a national number (without the dial code).
  final int length;

  /// Full-match rule for the national number.
  final RegExp pattern;

  /// Display grouping, e.g. [5, 5] → "98765 43210".
  final List<int> groups;

  static final List<CountryCode> all = [
    CountryCode(
      name: 'India',
      flag: '🇮🇳',
      dialCode: '+91',
      length: 10,
      pattern: RegExp(r'^[6-9]\d{9}$'),
      groups: const [5, 5],
    ),
    CountryCode(
      name: 'United States',
      flag: '🇺🇸',
      dialCode: '+1',
      length: 10,
      pattern: RegExp(r'^[2-9]\d{2}[2-9]\d{6}$'),
      groups: const [3, 3, 4],
    ),
    CountryCode(
      name: 'United Kingdom',
      flag: '🇬🇧',
      dialCode: '+44',
      length: 10,
      pattern: RegExp(r'^7\d{9}$'),
      groups: const [4, 6],
    ),
    CountryCode(
      name: 'United Arab Emirates',
      flag: '🇦🇪',
      dialCode: '+971',
      length: 9,
      pattern: RegExp(r'^5\d{8}$'),
      groups: const [2, 3, 4],
    ),
    CountryCode(
      name: 'Nepal',
      flag: '🇳🇵',
      dialCode: '+977',
      length: 10,
      pattern: RegExp(r'^9[78]\d{8}$'),
      groups: const [3, 7],
    ),
    CountryCode(
      name: 'Bangladesh',
      flag: '🇧🇩',
      dialCode: '+880',
      length: 10,
      pattern: RegExp(r'^1[3-9]\d{8}$'),
      groups: const [4, 6],
    ),
  ];

  static CountryCode get india => all.first;

  /// Keeps digits only.
  static String digitsOf(String input) => input.replaceAll(RegExp(r'\D'), '');

  /// "+919876543210" → "+91 98765 43210" (unknown codes are left as is).
  static String formatE164(String phone) {
    final matches = all.where((c) => phone.startsWith(c.dialCode)).toList()
      ..sort((a, b) => b.dialCode.length.compareTo(a.dialCode.length));
    if (matches.isEmpty) return phone;
    final country = matches.first;
    return '${country.dialCode} '
        '${country.format(phone.substring(country.dialCode.length))}';
  }

  bool isValid(String nationalNumber) =>
      pattern.hasMatch(digitsOf(nationalNumber));

  /// "+919876543210", the format the API expects.
  String toE164(String nationalNumber) =>
      '$dialCode${digitsOf(nationalNumber)}';

  /// Groups [digits] for display: "98765 43210".
  String format(String digits) {
    final clean = digitsOf(digits);
    final parts = <String>[];
    var start = 0;
    for (final size in groups) {
      if (start >= clean.length) break;
      final end = (start + size).clamp(0, clean.length);
      parts.add(clean.substring(start, end));
      start = end;
    }
    if (start < clean.length) parts.add(clean.substring(start));
    return parts.join(' ');
  }

  @override
  List<Object?> get props => [dialCode, name];
}
