import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/daily_summary.dart';
import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/partner_repository.dart';

part 'profile_event.dart';
part 'profile_state.dart';

class ProfileBloc extends Bloc<ProfileEvent, ProfileState> {
  ProfileBloc({required PartnerRepository repository})
    : _repository = repository,
      super(const ProfileState()) {
    // Also used to refresh after Edit profile returns.
    on<ProfileStarted>((event, emit) async {
      final profile = await _repository.fetchProfile();
      final summary = await _repository.fetchTodaySummary();
      emit(ProfileState(profile: profile, summary: summary));
    });
  }

  final PartnerRepository _repository;
}
