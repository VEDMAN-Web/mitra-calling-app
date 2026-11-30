import 'package:equatable/equatable.dart';

import '../../core/media/drive_url.dart';
import '../../core/network/api_exception.dart';

/// Body of `GET /api/discover/{partnerId}/videos`:
/// `{_id, video: {url}}` (the older `{_id, videos: [url...]}` shape is still
/// understood).
class PartnerVideosResponse extends Equatable {
  const PartnerVideosResponse({
    required this.id,
    this.video,
    this.videos = const [],
  });

  final String id;

  /// `video.url`: the partner's call video.
  final String? video;

  /// Older response shape: one video per call position.
  final List<String> videos;

  /// The video to play for a call, as a URL a player can stream (Google
  /// Drive links are converted). `video.url` when the API sends it, else
  /// `videos[index]`. Null when there is no usable URL.
  String? callVideoUrl(int index) {
    final single = video;
    if (single != null) return playableVideoUrl(single);
    return videoUrlAt(index);
  }

  /// `videos[index]` as a playable URL; null if there is none.
  String? videoUrlAt(int index) => index >= 0 && index < videos.length
      ? playableVideoUrl(videos[index])
      : null;

  factory PartnerVideosResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(
        'Unexpected server response.',
        type: ApiErrorType.parsing,
      );
    }
    final id = json['_id'] ?? json['id'];
    final video = json['video'];
    final url = video is Map ? video['url'] : video;
    final videos = json['videos'];
    return PartnerVideosResponse(
      id: id is String ? id : '',
      video: url is String && url.trim().isNotEmpty ? url.trim() : null,
      videos: videos is List
          ? [
              for (final v in videos)
                if (v is String && v.trim().isNotEmpty) v,
            ]
          : const [],
    );
  }

  @override
  List<Object?> get props => [id, video, videos];
}
