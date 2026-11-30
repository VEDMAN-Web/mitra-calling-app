part of 'profile_bloc.dart';

sealed class ProfileEvent extends Equatable {
  const ProfileEvent();

  @override
  List<Object?> get props => [];
}

/// Loads the menu and the account (`GET /api/users/me`). With [silent] the
/// current content stays on screen while the refresh runs.
class ProfileLoaded extends ProfileEvent {
  const ProfileLoaded({this.silent = false});

  final bool silent;

  @override
  List<Object?> get props => [silent];
}

/// Shows an updated user at once (e.g. the PATCH response after editing).
class ProfileUserUpdated extends ProfileEvent {
  const ProfileUserUpdated(this.user);

  final GuestUserModel user;

  @override
  List<Object?> get props => [user];
}
