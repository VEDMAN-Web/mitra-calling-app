import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/partner_repository.dart';

part 'create_profile_event.dart';
part 'create_profile_state.dart';

class CreateProfileBloc extends Bloc<CreateProfileEvent, CreateProfileState> {
  CreateProfileBloc({required this._repository})
    : super(const CreateProfileState()) {
    on<CreateProfileStarted>(_onStarted);
    on<CreateProfileNameChanged>(
      (e, emit) => _edit(emit, (p) => p.copyWith(displayName: e.name)),
    );
    on<CreateProfileAboutChanged>(
      (e, emit) => _edit(emit, (p) => p.copyWith(about: e.about)),
    );
    on<CreateProfileLanguageToggled>(_onLanguageToggled);
    on<CreateProfileAvatarPicked>(
      (e, emit) => emit(
        state.copyWith(avatarPath: e.path, status: CreateProfileStatus.ready),
      ),
    );
    on<CreateProfileSubmitted>(_onSubmitted);
  }

  final PartnerRepository _repository;

  Future<void> _onStarted(
    CreateProfileStarted event,
    Emitter<CreateProfileState> emit,
  ) async {
    emit(state.copyWith(status: CreateProfileStatus.loading));
    try {
      final profile = await _repository.fetchProfile();
      emit(state.copyWith(status: CreateProfileStatus.ready, profile: profile));
    } catch (e) {
      emit(
        state.copyWith(
          status: CreateProfileStatus.loadFailure,
          error: ApiException.messageOf(e),
        ),
      );
    }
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
    if (profile == null ||
        !state.canSubmit ||
        state.status == CreateProfileStatus.saving) {
      return;
    }
    emit(state.copyWith(status: CreateProfileStatus.saving));
    try {
      final saved = await _repository.updateProfile(
        name: profile.displayName,
        languages: profile.languages,
        bio: profile.about,
        avatarPath: state.avatarPath,
      );
      emit(state.copyWith(status: CreateProfileStatus.saved, profile: saved));
    } catch (e) {
      emit(
        state.copyWith(
          status: CreateProfileStatus.failure,
          error: ApiException.messageOf(e),
        ),
      );
    }
  }
}
