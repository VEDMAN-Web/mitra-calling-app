import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/media/image_picker_service.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/models/guest_user_model.dart';
import '../../../data/models/update_profile_request.dart';
import '../../../data/repositories/profile_repository.dart';

part 'edit_profile_event.dart';
part 'edit_profile_state.dart';

class EditProfileBloc extends Bloc<EditProfileEvent, EditProfileState> {
  EditProfileBloc({
    required ProfileRepository repository,
    required ImagePickerService imagePicker,
  }) : _repository = repository,
       _imagePicker = imagePicker,
       super(const EditProfileState()) {
    on<EditProfilePhotoPressed>(_onPhotoPressed);
    on<EditProfileSubmitted>(_onSubmitted);
  }

  final ProfileRepository _repository;
  final ImagePickerService _imagePicker;

  Future<void> _onPhotoPressed(
    EditProfilePhotoPressed event,
    Emitter<EditProfileState> emit,
  ) async {
    if (state.isSaving) return;
    try {
      final path = await _imagePicker.pickFromGallery();
      if (path != null) emit(state.copyWith(pickedImagePath: path));
    } catch (_) {
      emit(
        state.copyWith(
          errorMessage: AppStrings.galleryOpenFailed,
          errorId: state.errorId + 1,
        ),
      );
    }
  }

  Future<void> _onSubmitted(
    EditProfileSubmitted event,
    Emitter<EditProfileState> emit,
  ) async {
    if (state.isSaving) return; // no duplicate requests
    emit(state.copyWith(status: EditProfileStatus.saving));
    try {
      final response = await _repository.updateProfile(
        UpdateProfileRequest(
          name: event.name,
          age: event.age,
          imagePath: state.pickedImagePath,
        ),
      );
      emit(
        state.copyWith(
          status: EditProfileStatus.success,
          updatedUser: response.user,
        ),
      );
    } catch (e) {
      final isRejectedPhoto = e is ApiException && e.statusCode == 422;
      final isServerBusy = e is ApiException && e.statusCode == 429;
      final String message;
      if (isRejectedPhoto) {
        message = e.message.trim().isNotEmpty
            ? e.message
            : AppStrings.imageNotAllowed;
      } else if (isServerBusy) {
        message = e.message.trim().isNotEmpty
            ? e.message
            : AppStrings.serverBusyRetryLater;
      } else {
        message = e is ApiException
            ? e.message
            : AppStrings.somethingWentWrong;
      }
      emit(
        state.copyWith(
          status: EditProfileStatus.failure,
          clearPickedImage: isRejectedPhoto,
          errorMessage: message,
          errorId: state.errorId + 1,
        ),
      );
    }
  }
}
