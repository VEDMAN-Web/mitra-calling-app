import 'package:equatable/equatable.dart';

import '../../core/media/drive_url.dart';
import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';

/// Body of `GET /api/discover/{partnerId}/videos`:
/// `{_id, flag: "real" | "video", video: {url} | null}` (the older
/// `{_id, video: {url}}` without a flag and `{_id, videos: [url...]}` shapes
/// are still understood).
///
/// - `flag: "real"` and no video: a real (Agora) call, see [isRealCall];
/// - `flag: "video"` with a URL: the partner's video plays (existing flow);
/// - `flag: "video"` without a usable URL: "The Host is Busy".
class PartnerVideosResponse extends Equatable {
  const PartnerVideosResponse({
    required this.id,
    this.video,
    this.videos = const [],
    this.flag = '',
    this.index,
  });

  final String id;

  /// `real` or `video`; empty when the response has no flag (older shape).
  final String flag;

  /// `video.index` (0, 1 or 2): which of the partner's videos this is, sent
  /// by the server. Null when the response doesn't send one (older shape),
  /// in which case the caller counts calls itself.
  final int? index;

  /// A real call with the partner: the flag says `real` and no video came
  /// with it. (`real` with a video URL plays the video, as before.)
  bool get isRealCall =>
      flag == 'real' && (video == null || video!.trim().isEmpty);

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
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final id = json['_id'] ?? json['id'];
    final video = json['video'];
    final url = video is Map ? video['url'] : video;
    final rawIndex = video is Map ? video['index'] : null;
    final videos = json['videos'];
    final flag = json['flag'];
    return PartnerVideosResponse(
      id: id is String ? id : '',
      flag: flag is String ? flag.trim().toLowerCase() : '',
      video: url is String && url.trim().isNotEmpty ? url.trim() : null,
      index: rawIndex is num ? rawIndex.toInt() : int.tryParse('$rawIndex'),
      videos: videos is List
          ? [
              for (final v in videos)
                if (v is String && v.trim().isNotEmpty) v,
            ]
          : const [],
    );
  }

  @override
  List<Object?> get props => [id, video, videos, flag, index];
}
