part of 'create_profile_bloc.dart';

enum CreateProfileStatus { loading, loadFailure, ready, saving, saved, failure }

class CreateProfileState extends Equatable {
  const CreateProfileState({
    this.status = CreateProfileStatus.loading,
    this.profile,
    this.avatarPath,
    this.error,
  });

  final CreateProfileStatus status;
  final PartnerProfile? profile;

  /// A newly picked photo, uploaded on save.
  final String? avatarPath;
  final String? error;

  bool get canSubmit =>
      profile != null &&
      profile!.displayName.trim().isNotEmpty &&
      profile!.languages.isNotEmpty;

  CreateProfileState copyWith({
    CreateProfileStatus? status,
    PartnerProfile? profile,
    String? avatarPath,
    String? error,
  }) => CreateProfileState(
    status: status ?? this.status,
    profile: profile ?? this.profile,
    avatarPath: avatarPath ?? this.avatarPath,
    error: error,
  );

  @override
  List<Object?> get props => [status, profile, avatarPath, error];
}
