part of 'locale_bloc.dart';

sealed class LocaleEvent extends Equatable {
  const LocaleEvent();

  @override
  List<Object?> get props => [];
}

/// The user picked a language from the language sheet.
class LocaleChanged extends LocaleEvent {
  const LocaleChanged(this.language);

  final AppLanguage language;

  @override
  List<Object?> get props => [language];
}
