import 'package:equatable/equatable.dart';

import '../../core/network/api_config.dart';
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

/// One post image or reel video from `partner.assets` / `partner.reels`.
class PartnerMedia extends Equatable {
  const PartnerMedia({required this.url, this.thumbnailUrl});

  /// Image URL for a post, video URL for a reel.
  final String url;

  /// Optional still for a reel, when the API provides one.
  final String? thumbnailUrl;

  /// Reads a list whose items are either plain URL strings or objects
  /// carrying a URL. Items without a usable URL are skipped.
  static List<PartnerMedia> listFrom(Object? raw, {required bool reel}) {
    final out = <PartnerMedia>[];
    for (final item in Json.list(raw)) {
      final String? url;
      String? thumb;
      if (item is Map) {
        final m = Json.map(item);
        url = _absolute(
          Json.string(
            Json.pick(
              m,
              reel
                  ? ['url', 'videoUrl', 'video', 'mediaUrl', 'src']
                  : ['url', 'imageUrl', 'image', 'mediaUrl', 'src'],
            ),
          ),
        );
        thumb = _absolute(
          Json.string(
            Json.pick(m, [
              'thumbnailUrl',
              'thumbnail',
              'thumbUrl',
              'posterUrl',
            ]),
          ),
        );
      } else {
        url = _absolute(Json.string(item));
      }
      if (url != null) out.add(PartnerMedia(url: url, thumbnailUrl: thumb));
    }
    return out;
  }

  /// Relative paths are resolved against the API host.
  static String? _absolute(String? value) {
    if (value == null || value.isEmpty) return null;
    if (value.startsWith('http')) return value;
    if (value.startsWith('/')) {
      final base = Uri.parse(ApiConfig.baseUrl);
      return base.replace(path: value, query: '').toString();
    }
    return null;
  }

  Map<String, dynamic> toJson() => {'url': url, 'thumbnailUrl': thumbnailUrl};

  @override
  List<Object?> get props => [url, thumbnailUrl];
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
    this.assets = const [],
    this.reels = const [],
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
    assets: PartnerMedia.listFrom(json['assets'], reel: false),
    reels: PartnerMedia.listFrom(json['reels'], reel: true),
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

  /// Posts: images from `partner.assets`.
  final List<PartnerMedia> assets;

  /// Reels: videos from `partner.reels`.
  final List<PartnerMedia> reels;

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
    assets: assets,
    reels: reels,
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
    'assets': [for (final a in assets) a.toJson()],
    'reels': [for (final r in reels) r.toJson()],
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
    assets,
    reels,
  ];
}
