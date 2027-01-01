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
/// This partner went online / offline (`partner:status_changed`).
class ProfileDetailsStatusChanged extends ProfileDetailsEvent {
  const ProfileDetailsStatusChanged(this.isOnline);

  final bool isOnline;

  @override
  List<Object?> get props => [isOnline];
}

/// The socket reconnected: read the status again.
class ProfileDetailsStatusResynced extends ProfileDetailsEvent {
  const ProfileDetailsStatusResynced();
}

class ProfileDetailsRequested extends ProfileDetailsEvent {
  const ProfileDetailsRequested();
}

/// Live block / unblock update for this partner.
class ProfileDetailsBlockStatusChanged extends ProfileDetailsEvent {
  const ProfileDetailsBlockStatusChanged(this.isBlocked);

  final bool isBlocked;

  @override
  List<Object?> get props => [isBlocked];
}
