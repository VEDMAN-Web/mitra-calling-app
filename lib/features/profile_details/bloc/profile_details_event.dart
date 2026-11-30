part of 'profile_details_bloc.dart';

sealed class ProfileDetailsEvent extends Equatable {
  const ProfileDetailsEvent();

  @override
  List<Object?> get props => [];
}

/// The heart in the photo header was tapped.
class ProfileFavoriteToggled extends ProfileDetailsEvent {
  const ProfileFavoriteToggled();
}

/// Load (or retry loading) the partner's full profile from the API.
class ProfileDetailsRequested extends ProfileDetailsEvent {
  const ProfileDetailsRequested();
}
