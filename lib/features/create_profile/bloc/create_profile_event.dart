part of 'create_profile_bloc.dart';

sealed class CreateProfileEvent extends Equatable {
  const CreateProfileEvent();

  @override
  List<Object?> get props => [];
}

class CreateProfileStarted extends CreateProfileEvent {
  const CreateProfileStarted();
}

class CreateProfileNameChanged extends CreateProfileEvent {
  const CreateProfileNameChanged(this.name);
  final String name;

  @override
  List<Object?> get props => [name];
}

class CreateProfileAboutChanged extends CreateProfileEvent {
  const CreateProfileAboutChanged(this.about);
  final String about;

  @override
  List<Object?> get props => [about];
}

class CreateProfileLanguageToggled extends CreateProfileEvent {
  const CreateProfileLanguageToggled(this.language);
  final String language;

  @override
  List<Object?> get props => [language];
}

class CreateProfileAvatarPicked extends CreateProfileEvent {
  const CreateProfileAvatarPicked(this.path);
  final String path;

  @override
  List<Object?> get props => [path];
}

class CreateProfileAgeChanged extends CreateProfileEvent {
  const CreateProfileAgeChanged(this.text);
  final String text;

  @override
  List<Object?> get props => [text];
}

/// The one preview-video slot was picked (or replaced).
class CreateProfilePreviewVideoPicked extends CreateProfileEvent {
  const CreateProfilePreviewVideoPicked(this.path);
  final String path;

  @override
  List<Object?> get props => [path];
}

/// One of the 3 profile-video slots was picked (or replaced).
class CreateProfileVideoPicked extends CreateProfileEvent {
  const CreateProfileVideoPicked(this.slot, this.path);
  final int slot;
  final String path;

  @override
  List<Object?> get props => [slot, path];
}

/// More gallery photos were picked; added up to the 5-photo limit.
class CreateProfileGalleryPicked extends CreateProfileEvent {
  const CreateProfileGalleryPicked(this.paths);
  final List<String> paths;

  @override
  List<Object?> get props => [paths];
}

class CreateProfileGalleryPhotoRemoved extends CreateProfileEvent {
  const CreateProfileGalleryPhotoRemoved(this.index);
  final int index;

  @override
  List<Object?> get props => [index];
}

class CreateProfileSubmitted extends CreateProfileEvent {
  const CreateProfileSubmitted();
}

/// Reloads profile videos in Edit Profile mode (`GET /partners/me/videos`).
class CreateProfileVideosReloadRequested extends CreateProfileEvent {
  const CreateProfileVideosReloadRequested();
}

/// Uploads one profile video (`POST /partners/me/videos`, field `video`).
class CreateProfileSingleVideoUploaded extends CreateProfileEvent {
  const CreateProfileSingleVideoUploaded(this.path);
  final String path;

  @override
  List<Object?> get props => [path];
}

/// Deletes the profile video at 0-based [index] (`DELETE /partners/me/videos/{index}`).
class CreateProfileVideoDeleted extends CreateProfileEvent {
  const CreateProfileVideoDeleted(this.index);
  final int index;

  @override
  List<Object?> get props => [index];
}

/// Uploads or replaces the single preview video (`POST /partners/me/preview-video`).
class CreateProfilePreviewVideoUploaded extends CreateProfileEvent {
  const CreateProfilePreviewVideoUploaded(this.path);
  final String path;

  @override
  List<Object?> get props => [path];
}

/// Deletes the single preview video (`DELETE /partners/me/preview-video`).
class CreateProfilePreviewVideoDeleted extends CreateProfileEvent {
  const CreateProfilePreviewVideoDeleted();
}
