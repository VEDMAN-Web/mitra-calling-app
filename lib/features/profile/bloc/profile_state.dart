part of 'profile_bloc.dart';

class ProfileState extends Equatable {
  const ProfileState({this.profile, this.summary});

  final PartnerProfile? profile;
  final DailySummary? summary;

  bool get isLoading => profile == null || summary == null;

  @override
  List<Object?> get props => [profile, summary];
}
