part of 'locale_bloc.dart';

class LocaleState extends Equatable {
  const LocaleState({required this.language});

  final AppLanguage language;

  LocaleState copyWith({AppLanguage? language}) =>
      LocaleState(language: language ?? this.language);

  @override
  List<Object?> get props => [language];
}
