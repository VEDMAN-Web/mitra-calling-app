import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';

enum VerificationStatus {
  notSubmitted('not_submitted'),
  inReview('in_review'),
  approved('approved'),
  rejected('rejected');

  const VerificationStatus(this.apiValue);

  final String apiValue;

  static VerificationStatus fromApi(Object? value) => values.firstWhere(
    (s) => s.apiValue == value,
    orElse: () => VerificationStatus.notSubmitted,
  );
}

/// The signed-in partner (`Partner` in the API).
class PartnerProfile extends Equatable {
  const PartnerProfile({
    required this.id,
    required this.displayName,
    this.partnerCode = '',
    this.age,
    this.languages = const [],
    this.about = '',
    this.avatarUrl,
    this.phone,
    this.email,
    this.isOnline = false,
    this.verificationStatus = VerificationStatus.notSubmitted,
  });

  factory PartnerProfile.fromJson(Map<String, dynamic> json) => PartnerProfile(
    id: Json.id(json['_id'] ?? json['id']),
    partnerCode: Json.string(json['partnerCode']) ?? '',
    displayName: Json.string(json['name']) ?? '',
    age: Json.integer(json['age']),
    languages: Json.strings(json['languages']),
    about: Json.string(json['bio']) ?? '',
    avatarUrl: Json.string(json['avatarUrl']),
    phone: Json.string(json['phone']),
    email: Json.string(json['email']),
    isOnline: Json.boolean(json['isOnline']),
    verificationStatus: VerificationStatus.fromApi(json['verificationStatus']),
  );

  final String id;
  final String partnerCode;
  final String displayName;
  final int? age;
  final List<String> languages;
  final String about;
  final String? avatarUrl;
  final String? phone;
  final String? email;
  final bool isOnline;
  final VerificationStatus verificationStatus;

  bool get isVerified => verificationStatus == VerificationStatus.approved;

  /// Shown on My profile; falls back to the id if no code was issued.
  String get partnerId => partnerCode.isNotEmpty ? partnerCode : id;

  PartnerProfile copyWith({
    String? displayName,
    int? age,
    List<String>? languages,
    String? about,
    String? avatarUrl,
    bool? isOnline,
    VerificationStatus? verificationStatus,
  }) => PartnerProfile(
    id: id,
    partnerCode: partnerCode,
    displayName: displayName ?? this.displayName,
    age: age ?? this.age,
    languages: languages ?? this.languages,
    about: about ?? this.about,
    avatarUrl: avatarUrl ?? this.avatarUrl,
    phone: phone,
    email: email,
    isOnline: isOnline ?? this.isOnline,
    verificationStatus: verificationStatus ?? this.verificationStatus,
  );

  Map<String, dynamic> toJson() => {
    '_id': id,
    'partnerCode': partnerCode,
    'name': displayName,
    'age': age,
    'languages': languages,
    'bio': about,
    'avatarUrl': avatarUrl,
    'phone': phone,
    'email': email,
    'isOnline': isOnline,
    'verificationStatus': verificationStatus.apiValue,
  };

  @override
  List<Object?> get props => [
    id,
    partnerCode,
    displayName,
    age,
    languages,
    about,
    avatarUrl,
    phone,
    email,
    isOnline,
    verificationStatus,
  ];
}
