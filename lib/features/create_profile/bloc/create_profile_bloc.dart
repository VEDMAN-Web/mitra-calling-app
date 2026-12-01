import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/partner_repository.dart';

part 'create_profile_event.dart';
part 'create_profile_state.dart';

class CreateProfileBloc extends Bloc<CreateProfileEvent, CreateProfileState> {
  CreateProfileBloc({required PartnerRepository repository})
    : _repository = repository,
      super(const CreateProfileState()) {
    on<CreateProfileStarted>(_onStarted);
    on<CreateProfileNameChanged>(
      (e, emit) => _edit(emit, (p) => p.copyWith(displayName: e.name)),
    );
    on<CreateProfileAboutChanged>(
      (e, emit) => _edit(emit, (p) => p.copyWith(about: e.about)),
    );
    on<CreateProfileLanguageToggled>(_onLanguageToggled);
    on<CreateProfileSubmitted>(_onSubmitted);
  }

  final PartnerRepository _repository;

  Future<void> _onStarted(
    CreateProfileStarted event,
    Emitter<CreateProfileState> emit,
  ) async {
    final profile = await _repository.fetchProfile();
    emit(state.copyWith(status: CreateProfileStatus.ready, profile: profile));
  }

  void _edit(
    Emitter<CreateProfileState> emit,
    PartnerProfile Function(PartnerProfile) change,
  ) {
    final profile = state.profile;
    if (profile == null) return;
    emit(
      state.copyWith(
        status: CreateProfileStatus.ready,
        profile: change(profile),
      ),
    );
  }

  void _onLanguageToggled(
    CreateProfileLanguageToggled event,
    Emitter<CreateProfileState> emit,
  ) {
    _edit(emit, (p) {
      final languages = [...p.languages];
      if (!languages.remove(event.language)) languages.add(event.language);
      return p.copyWith(languages: languages);
    });
  }

  Future<void> _onSubmitted(
    CreateProfileSubmitted event,
    Emitter<CreateProfileState> emit,
  ) async {
    final profile = state.profile;
    if (profile == null || !state.canSubmit) return;
    emit(state.copyWith(status: CreateProfileStatus.saving));
    try {
      await _repository.saveProfile(profile);
      emit(state.copyWith(status: CreateProfileStatus.saved));
    } catch (_) {
      emit(state.copyWith(status: CreateProfileStatus.failure));
    }
  }
}
