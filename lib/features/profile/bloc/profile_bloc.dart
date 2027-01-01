import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/guest_user_model.dart';
import '../../../data/models/profile_menu_item.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../../data/repositories/safety_repository.dart';

part 'profile_event.dart';
part 'profile_state.dart';

class ProfileBloc extends Bloc<ProfileEvent, ProfileState> {
  ProfileBloc({
    required ProfileRepository repository,
    SafetyRepository? safetyRepository,
  }) : _repository = repository,
       _safetyRepository = safetyRepository,
       super(const ProfileState()) {
    on<ProfileLoaded>(_onLoaded);
    on<ProfileUserUpdated>(
      (event, emit) => emit(
        ProfileState(
          menuItems: state.menuItems,
          status: ProfileStatus.success,
          user: event.user,
          totalFavorites: state.totalFavorites,
        ),
      ),
    );
  }

  final ProfileRepository _repository;
  final SafetyRepository? _safetyRepository;

  Future<void> _onLoaded(
    ProfileLoaded event,
    Emitter<ProfileState> emit,
  ) async {
    final menu = _repository.getMenuItems();
    final hasData = state.user != null;
    if (!(event.silent && hasData)) {
      emit(ProfileState(menuItems: menu));
    }
    try {
      final response = await _repository.getMyProfile();
      _safetyRepository?.syncBlockedIds(response.blockedPartnerIds);
      emit(
        ProfileState(
          menuItems: menu,
          status: ProfileStatus.success,
          user: response.user,
          totalFavorites: response.totalFavorites,
        ),
      );
    } catch (e) {
      // A quiet refresh that fails keeps what is already shown.
      if (event.silent && hasData) return;
      emit(
        ProfileState(
          menuItems: menu,
          status: ProfileStatus.failure,
          errorMessage: e is ApiException
              ? e.message
              : AppStrings.somethingWentWrong,
        ),
      );
    }
  }
}
