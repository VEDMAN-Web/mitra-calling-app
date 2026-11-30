import 'package:equatable/equatable.dart';

/// What to send to `PATCH /api/users/me` (as multipart/form-data).
/// Null fields are left out of the request.
class UpdateProfileRequest extends Equatable {
  const UpdateProfileRequest({
    this.name,
    this.age,
    this.avatarUrl,
    this.imagePath,
  });

  final String? name;
  final int? age;
  final String? avatarUrl;

  /// Local file path of the picture to upload (form field `image`).
  final String? imagePath;

  bool get isEmpty =>
      name == null && age == null && avatarUrl == null && imagePath == null;

  /// The text fields, as sent in the form.
  Map<String, String> get fields => {
    'name': ?name,
    if (age != null) 'age': '$age',
    'avatarUrl': ?avatarUrl,
  };

  @override
  List<Object?> get props => [name, age, avatarUrl, imagePath];
}
