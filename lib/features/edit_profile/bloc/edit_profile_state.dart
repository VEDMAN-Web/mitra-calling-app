part of 'edit_profile_bloc.dart';

enum EditProfileStatus { idle, saving, success, failure }

class EditProfileState extends Equatable {
  const EditProfileState({
    this.status = EditProfileStatus.idle,
    this.pickedImagePath,
    this.errorMessage,
    this.errorId = 0,
    this.updatedUser,
  });

  final EditProfileStatus status;

  /// Picture chosen from the gallery, not uploaded yet.
  final String? pickedImagePath;
  final String? errorMessage;

  /// Changes for every new error so the same message can show twice.
  final int errorId;
  final GuestUserModel? updatedUser;

  bool get isSaving => status == EditProfileStatus.saving;

  EditProfileState copyWith({
    EditProfileStatus? status,
    String? pickedImagePath,
    bool clearPickedImage = false,
    String? errorMessage,
    int? errorId,
    GuestUserModel? updatedUser,
  }) => EditProfileState(
    status: status ?? this.status,
    pickedImagePath: clearPickedImage
        ? null
        : (pickedImagePath ?? this.pickedImagePath),
    errorMessage: errorMessage,
    errorId: errorId ?? this.errorId,
    updatedUser: updatedUser ?? this.updatedUser,
  );

  @override
  List<Object?> get props => [
    status,
    pickedImagePath,
    errorMessage,
    errorId,
    updatedUser,
  ];
}
