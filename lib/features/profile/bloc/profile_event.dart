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

/// Permanently deletes the account on the server, then clears the session.
/// Reuses the logout progress/result flags so the screen behaves the same.
class ProfileDeleteAccountRequested extends ProfileEvent {
  const ProfileDeleteAccountRequested();
}

/// Uploads new posts (images, via the asset API) or one reel (video), then
/// refreshes the profile so the new media shows up.
class ProfileMediaUploadRequested extends ProfileEvent {
  const ProfileMediaUploadRequested({
    required this.paths,
    required this.isReel,
  });

  final List<String> paths;
  final bool isReel;

  @override
  List<Object?> get props => [paths, isReel];
}
