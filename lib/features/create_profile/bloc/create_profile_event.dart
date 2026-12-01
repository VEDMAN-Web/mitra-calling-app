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

class CreateProfileSubmitted extends CreateProfileEvent {
  const CreateProfileSubmitted();
}
