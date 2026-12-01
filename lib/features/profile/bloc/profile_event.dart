part of 'profile_bloc.dart';

sealed class ProfileEvent extends Equatable {
  const ProfileEvent();

  @override
  List<Object?> get props => [];
}

class ProfileStarted extends ProfileEvent {
  const ProfileStarted();
}

/// Logs out on the server, then clears the saved session on this device.
class ProfileLogoutRequested extends ProfileEvent {
  const ProfileLogoutRequested();
}
