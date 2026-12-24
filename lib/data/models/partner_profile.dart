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
    this.previewVideoUrl,
    this.previewVideoStatus,
  });

  static PartnerMedia? _previewFrom(Object? raw) {
    if (raw is Map) {
      final m = Json.map(raw);
      final url = PartnerMedia._absolute(
        Json.string(
          Json.pick(m, ['url', 'videoUrl', 'video', 'mediaUrl', 'src']),
        ),
      );
      final thumb = PartnerMedia._absolute(
        Json.string(
          Json.pick(m, ['thumbnailUrl', 'thumbnail', 'thumbUrl', 'posterUrl']),
        ),
      );
      return url == null ? null : PartnerMedia(url: url, thumbnailUrl: thumb);
    }
    final url = PartnerMedia._absolute(Json.string(raw));
    return url == null ? null : PartnerMedia(url: url);
  }

  factory PartnerProfile.fromJson(Map<String, dynamic> json) {
    final preview =
        _previewFrom(json['previewVideoUrl']) ??
        _previewFrom(json['previewVideo']);
    return PartnerProfile(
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
      verificationStatus: VerificationStatus.fromApi(
        json['verificationStatus'],
      ),
      assets: PartnerMedia.listFrom(json['assets'], reel: false),
      reels: PartnerMedia.listFrom(json['reels'], reel: true),
      previewVideoUrl: preview?.url,
      previewVideoStatus: Json.string(json['previewVideoStatus']),
    );
  }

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

  /// Optional single preview video shown on the partner's card.
  final String? previewVideoUrl;
  final String? previewVideoStatus;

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
    String? previewVideoUrl,
    String? previewVideoStatus,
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
    previewVideoUrl: previewVideoUrl ?? this.previewVideoUrl,
    previewVideoStatus: previewVideoStatus ?? this.previewVideoStatus,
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
    if (previewVideoUrl != null) 'previewVideoUrl': previewVideoUrl,
    if (previewVideoStatus != null) 'previewVideoStatus': previewVideoStatus,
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
    previewVideoUrl,
    previewVideoStatus,
  ];
}

/// Response of `GET /partners/me/videos`: preview video, profile videos, and
/// reels in one payload.
class PartnerVideosInfo extends Equatable {
  const PartnerVideosInfo({
    this.previewVideo,
    this.previewVideoStatus,
    this.videos = const [],
    this.reels = const [],
  });

  final PartnerMedia? previewVideo;
  final String? previewVideoStatus;
  final List<PartnerMedia> videos;
  final List<PartnerMedia> reels;

  factory PartnerVideosInfo.fromResponse(Object? body) {
    if (body is List) {
      return PartnerVideosInfo(videos: PartnerMedia.listFrom(body, reel: true));
    }
    final root = Json.map(body);
    final data = root['data'];
    final dataMap = Json.map(data);
    final partnerMap = Json.map(root['partner']);
    final scope = dataMap.isNotEmpty
        ? dataMap
        : (partnerMap.isNotEmpty ? partnerMap : root);

    final rawVideos =
        scope['videos'] ?? (data is List ? data : root['videos']);
    final rawReels = scope['reels'] ?? root['reels'];
    final rawPreview =
        scope['previewVideo'] ??
        scope['previewVideoUrl'] ??
        root['previewVideo'] ??
        root['previewVideoUrl'];
    final preview = PartnerProfile._previewFrom(rawPreview);
    final previewStatus =
        Json.string(scope['previewVideoStatus']) ??
        Json.string(root['previewVideoStatus']) ??
        (rawPreview is Map
            ? Json.string(Json.map(rawPreview)['status'])
            : null);

    return PartnerVideosInfo(
      previewVideo: preview,
      previewVideoStatus: previewStatus,
      videos: PartnerMedia.listFrom(rawVideos, reel: true),
      reels: PartnerMedia.listFrom(rawReels, reel: true),
    );
  }

  @override
  List<Object?> get props => [previewVideo, previewVideoStatus, videos, reels];
}

/// Admin-configurable upload size limits (in MB) from
/// `GET /partners/upload-limits`.
class PartnerUploadLimits extends Equatable {
  const PartnerUploadLimits({
    this.profilePhotoMb = defaultProfilePhotoMb,
    this.galleryImageMb = defaultGalleryImageMb,
    this.previewVideoMb = defaultPreviewVideoMb,
    this.profileVideoMb = defaultProfileVideoMb,
    this.reelMb = defaultReelMb,
  });

  static const num defaultProfilePhotoMb = 10;
  static const num defaultGalleryImageMb = 2;
  static const num defaultPreviewVideoMb = 100;
  static const num defaultProfileVideoMb = 100;
  static const num defaultReelMb = 50;

  final num profilePhotoMb;
  final num galleryImageMb;
  final num previewVideoMb;
  final num profileVideoMb;
  final num reelMb;

  static num _pickMb(Map<String, dynamic> map, List<String> keys, num fallback) {
    final value = Json.number(Json.pick(map, keys));
    return (value != null && value > 0) ? value : fallback;
  }

  factory PartnerUploadLimits.fromJson(Object? body) {
    final root = Json.map(body);
    final nested = Json.map(
      Json.pick(root, const ['limits', 'uploadLimits', 'data']),
    );
    final map = nested.isNotEmpty ? {...root, ...nested} : root;
    return PartnerUploadLimits(
      profilePhotoMb: _pickMb(map, const [
        'profilePhotoMb',
        'profilePhoto',
        'profile_photo_mb',
        'profile_photo',
        'avatarMb',
        'avatar',
      ], defaultProfilePhotoMb),
      galleryImageMb: _pickMb(map, const [
        'galleryImageMb',
        'galleryImage',
        'gallery_image_mb',
        'gallery_image',
        'assetMb',
        'asset',
      ], defaultGalleryImageMb),
      previewVideoMb: _pickMb(map, const [
        'previewVideoMb',
        'previewVideo',
        'preview_video_mb',
        'preview_video',
      ], defaultPreviewVideoMb),
      profileVideoMb: _pickMb(map, const [
        'profileVideoMb',
        'profileVideo',
        'profile_video_mb',
        'profile_video',
        'videoMb',
        'video',
      ], defaultProfileVideoMb),
      reelMb: _pickMb(map, const [
        'reelMb',
        'reel',
        'reel_mb',
      ], defaultReelMb),
    );
  }

  @override
  List<Object?> get props => [
    profilePhotoMb,
    galleryImageMb,
    previewVideoMb,
    profileVideoMb,
    reelMb,
  ];
}
