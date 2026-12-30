import 'package:equatable/equatable.dart';

import '../../core/network/api_config.dart';
import 'profile_model.dart';

enum ProfileMediaType { video, image }

/// One slide of the Profile Details media carousel.
class ProfileMedia extends Equatable {
  const ProfileMedia.video(this.url) : type = ProfileMediaType.video;
  const ProfileMedia.image(this.url) : type = ProfileMediaType.image;

  final ProfileMediaType type;

  /// Playable video URL or full image URL.
  final String url;

  bool get isVideo => type == ProfileMediaType.video;

  @override
  List<Object?> get props => [type, url];
}

extension ProfileMediaList on ProfileModel {
  /// Carousel slides: the preview video first (when there is a usable one),
  /// then every photo in [ProfileModel.assets] in its original order.
  /// Blank asset entries are skipped.
  List<ProfileMedia> get media => [
    if (previewVideoUrl case final video?) ProfileMedia.video(video),
    for (final asset in assets)
      if (asset.trim().isNotEmpty)
        ProfileMedia.image(ApiConfig.resolveUrl(asset)),
  ];
}
