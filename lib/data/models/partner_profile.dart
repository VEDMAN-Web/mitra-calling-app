import 'package:equatable/equatable.dart';

class PartnerProfile extends Equatable {
  const PartnerProfile({
    required this.displayName,
    required this.age,
    required this.languages,
    required this.about,
    required this.photo,
    required this.partnerId,
    this.isVerified = false,
  });

  final String displayName;
  final int age;
  final List<String> languages;
  final String about;

  /// Asset path or URL of the profile photo.
  final String photo;
  final String partnerId;
  final bool isVerified;

  PartnerProfile copyWith({
    String? displayName,
    int? age,
    List<String>? languages,
    String? about,
    String? photo,
    bool? isVerified,
  }) => PartnerProfile(
    displayName: displayName ?? this.displayName,
    age: age ?? this.age,
    languages: languages ?? this.languages,
    about: about ?? this.about,
    photo: photo ?? this.photo,
    partnerId: partnerId,
    isVerified: isVerified ?? this.isVerified,
  );

  @override
  List<Object?> get props => [
    displayName,
    age,
    languages,
    about,
    photo,
    partnerId,
    isVerified,
  ];
}
