import 'package:equatable/equatable.dart';

import '../../core/media/drive_url.dart';
import '../../core/network/api_config.dart';

/// One profile returned by `GET /api/discover`. Missing / null fields fall
/// back to empty values.
class ProfileModel extends Equatable {
  const ProfileModel({
    required this.id,
    required this.name,
    this.age = 0,
    this.bio = '',
    this.avatarUrl = '',
    this.selfieImageUrl = '',
    this.previewUrl = '',
    this.assets = const [],
    this.videos = const [],
    this.languages = const [],
    this.isOnline = false,
    this.isVip = false,
    this.isReal = false,
    this.isOnCall = false,
    this.isFavorited = false,
    this.isBlocked = false,
    this.callMinutes,
    this.callDiamonds,
    this.createdAt,
  });

  final String id;
  final String name;
  final int age;
  final String bio;

  /// Usually a server-relative path such as `/uploads/partners/x.jpg`.
  final String avatarUrl;

  /// Usually already an absolute URL.
  final String selfieImageUrl;

  /// Short preview video, usually a Google Drive share link.
  final String previewUrl;

  /// Extra photo URLs.
  final List<String> assets;

  /// Partner video URLs shown in Profile Details.
  final List<String> videos;
  final List<String> languages;
  final bool isOnline;
  final bool isVip;

  /// Whether this partner supports real (Agora) calls.
  final bool isReal;

  /// Whether this partner is on a call with someone else right now.
  final bool isOnCall;
  final bool isFavorited;

  /// Whether **this user** has blocked this partner.
  final bool isBlocked;

  /// Optional call pricing ("[callMinutes] minutes for [callDiamonds]
  /// diamonds"). The API does not send it yet; the UI hides it when null.
  final int? callMinutes;
  final int? callDiamonds;

  /// When the profile was created (null when missing or unparseable).
  final DateTime? createdAt;

  factory ProfileModel.fromJson(Map<String, dynamic> json) {
    final languages = json['languages'];
    final assets = json['assets'];
    final videos = _parseVideos(json['videos'], json['reels']);
    return ProfileModel(
      id: _string(json['id'] ?? json['_id']),
      name: _string(json['name']),
      age: parseInt(json['age']) ?? 0,
      bio: _string(json['bio']),
      avatarUrl: _string(json['avatarUrl']),
      selfieImageUrl: _string(json['selfieImageUrl']),
      previewUrl: _string(json['previewUrl']),
      assets: assets is List ? assets.whereType<String>().toList() : const [],
      videos: videos,
      languages: languages is List
          ? languages.whereType<String>().toList()
          : const [],
      isOnline: json['isOnline'] == true,
      isVip: json['isVip'] == true,
      isReal: json['isReal'] == true,
      isOnCall: json['isOnCall'] == true,
      isFavorited: json['isFavorited'] == true,
      isBlocked: json['isBlocked'] == true,
      callMinutes: parseInt(json['callMinutes']),
      callDiamonds: parseInt(json['callDiamonds']),
      createdAt: _date(json['createdAt']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'age': age,
    'bio': bio,
    'avatarUrl': avatarUrl,
    'selfieImageUrl': selfieImageUrl,
    'previewUrl': previewUrl,
    'assets': assets,
    'videos': videos,
    'languages': languages,
    'isOnline': isOnline,
    'isVip': isVip,
    'isReal': isReal,
    'isOnCall': isOnCall,
    'isFavorited': isFavorited,
    'isBlocked': isBlocked,
    if (callMinutes != null) 'callMinutes': callMinutes,
    if (callDiamonds != null) 'callDiamonds': callDiamonds,
    if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
  };

  static String _string(Object? value) => value is String ? value : '';

  static List<String> _parseVideos(Object? rawVideos, Object? rawReels) {
    final seen = <String>{};
    final result = <String>[];
    for (final source in [rawVideos, rawReels]) {
      if (source is! List) continue;
      for (final item in source) {
        final String? url;
        if (item is String) {
          url = item.trim();
        } else if (item is Map) {
          url = '${item['reelUrl'] ?? item['videoUrl'] ?? item['url'] ?? ''}'
              .trim();
        } else {
          url = null;
        }
        if (url != null && url.isNotEmpty && seen.add(url)) {
          result.add(url);
        }
      }
    }
    return result;
  }

  static DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;

  /// Accepts numbers and numeric strings; anything else becomes null.
  static int? parseInt(Object? value) => switch (value) {
    num() => value.toInt(),
    String() => int.tryParse(value),
    _ => null,
  };

  /// Full image URL (relative paths resolved against the API base URL),
  /// or null when the profile has no image.
  String? get imageUrl {
    for (final candidate in [avatarUrl, selfieImageUrl]) {
      if (candidate.trim().isNotEmpty) return ApiConfig.resolveUrl(candidate);
    }
    return null;
  }

  /// Discover grid photo: the selfie, or the avatar only when there is no
  /// selfie. Relative paths are resolved against the API base URL.
  String? get selfieUrl {
    for (final candidate in [selfieImageUrl, avatarUrl]) {
      if (candidate.trim().isNotEmpty) return ApiConfig.resolveUrl(candidate);
    }
    return null;
  }

  /// Discover grid photo: for non-real partners (`isReal == false`), uses the
  /// first image in [assets] (or null if empty); for real partners, uses
  /// [avatarUrl]. Returns null when missing.
  String? get avatarImageUrl {
    if (!isReal) {
      for (final asset in assets) {
        if (asset.trim().isNotEmpty) return ApiConfig.resolveUrl(asset);
      }
      return null;
    }
    return avatarUrl.trim().isEmpty ? null : ApiConfig.resolveUrl(avatarUrl);
  }

  /// [previewUrl] as a URL a video player can stream (Drive links are
  /// converted), or null when there is no usable video.
  String? get videoUrl {
    final trimmed = previewUrl.trim();
    if (trimmed.isEmpty || _stockClip.hasMatch(trimmed)) return null;
    return playableVideoUrl(ApiConfig.resolveUrl(trimmed));
  }

  /// Playable [previewUrl] for Profile Details (always included at index 0
  /// whenever [previewUrl] is present).
  String? get previewVideoUrl {
    final trimmed = previewUrl.trim();
    if (trimmed.isEmpty) return null;
    return playableVideoUrl(ApiConfig.resolveUrl(trimmed));
  }

  /// Playable URLs from [videos] (Drive links converted, relative paths
  /// resolved against the API base URL).
  List<String> get videoUrls {
    final result = <String>[];
    for (final raw in videos) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final resolved = playableVideoUrl(trimmed) ?? ApiConfig.resolveUrl(trimmed);
      if (resolved.isNotEmpty) result.add(resolved);
    }
    return result;
  }

  /// The server was filled with stock adverts as preview clips, named
  /// `<partner id>-preview.mp4`. They do not show the partner: the photo is
  /// shown instead until a real clip is uploaded in the admin panel.
  static final RegExp _stockClip = RegExp(r'/[0-9a-f]{24}-preview\.mp4$');

  String get title => age > 0 ? '$name, $age' : name;

  bool get hasCallPricing =>
      callMinutes != null && callDiamonds != null && callMinutes! > 0;

  ProfileModel copyWith({bool? isFavorited, bool? isOnline, bool? isBlocked}) =>
      ProfileModel(
        id: id,
        name: name,
        age: age,
        bio: bio,
        avatarUrl: avatarUrl,
        selfieImageUrl: selfieImageUrl,
        previewUrl: previewUrl,
        assets: assets,
        videos: videos,
        languages: languages,
        isOnline: isOnline ?? this.isOnline,
        isVip: isVip,
        isReal: isReal,
        isOnCall: isOnCall,
        isFavorited: isFavorited ?? this.isFavorited,
        isBlocked: isBlocked ?? this.isBlocked,
        callMinutes: callMinutes,
        callDiamonds: callDiamonds,
        createdAt: createdAt,
      );

  @override
  List<Object?> get props => [
    id,
    name,
    age,
    bio,
    avatarUrl,
    selfieImageUrl,
    previewUrl,
    assets,
    videos,
    languages,
    isOnline,
    isVip,
    isReal,
    isOnCall,
    isFavorited,
    isBlocked,
    callMinutes,
    callDiamonds,
    createdAt,
  ];
}
