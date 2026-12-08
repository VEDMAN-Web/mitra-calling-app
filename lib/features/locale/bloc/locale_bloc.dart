import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/localization/app_language.dart';
import '../../../data/repositories/locale_repository.dart';

part 'locale_event.dart';
part 'locale_state.dart';

/// The app's current display language: loaded once from [LocaleRepository]
/// at startup, changed from the language sheet, and kept in sync with
/// [AppStrings] (read by code with no [BuildContext], such as Blocs).
class LocaleBloc extends Bloc<LocaleEvent, LocaleState> {
  LocaleBloc({required LocaleRepository repository})
    : _repository = repository,
      super(LocaleState(language: repository.load())) {
    AppStrings.setLanguage(state.language);
    on<LocaleChanged>(_onChanged);
  }

  final LocaleRepository _repository;

  Future<void> _onChanged(
    LocaleChanged event,
    Emitter<LocaleState> emit,
  ) async {
    if (event.language == state.language) return;
    AppStrings.setLanguage(event.language);
    emit(state.copyWith(language: event.language));
    await _repository.save(event.language);
  }
}
