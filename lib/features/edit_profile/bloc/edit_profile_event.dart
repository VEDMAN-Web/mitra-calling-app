part of 'edit_profile_bloc.dart';

sealed class EditProfileEvent extends Equatable {
  const EditProfileEvent();

  @override
  List<Object?> get props => [];
}

/// The camera badge / photo was tapped: open the gallery.
class EditProfilePhotoPressed extends EditProfileEvent {
  const EditProfilePhotoPressed();
}

class EditProfileSubmitted extends EditProfileEvent {
  const EditProfileSubmitted({required this.name, this.age});

  final String name;
  final int? age;

  @override
  List<Object?> get props => [name, age];
}
