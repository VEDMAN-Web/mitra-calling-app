part of 'create_profile_bloc.dart';

enum CreateProfileStatus { loading, ready, saving, saved, failure }

class CreateProfileState extends Equatable {
  const CreateProfileState({
    this.status = CreateProfileStatus.loading,
    this.profile,
  });

  final CreateProfileStatus status;
  final PartnerProfile? profile;

  bool get canSubmit =>
      profile != null &&
      profile!.displayName.trim().isNotEmpty &&
      profile!.languages.isNotEmpty;

  CreateProfileState copyWith({
    CreateProfileStatus? status,
    PartnerProfile? profile,
  }) => CreateProfileState(
    status: status ?? this.status,
    profile: profile ?? this.profile,
  );

  @override
  List<Object?> get props => [status, profile];
}
