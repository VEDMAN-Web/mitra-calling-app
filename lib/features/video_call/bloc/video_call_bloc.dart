import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../data/models/partner_videos_response.dart';
import '../../../data/repositories/discover_repository.dart';

part 'video_call_event.dart';
part 'video_call_state.dart';

/// Loads the accepted partner's call video from
/// `GET /api/discover/{partnerId}/videos` (`video.url`). Each call screen
/// has its own bloc for its own partner, so another partner's video can
/// never show up.
class VideoCallBloc extends Bloc<VideoCallEvent, VideoCallState> {
  VideoCallBloc({
    required DiscoverRepository repository,
    required this.partnerId,
    this.videoIndex = 0,
    this.preloaded,
  }) : _repository = repository,
       super(const VideoCallState()) {
    on<VideoCallStarted>(_onStarted);
    on<VideoCallVideoPlaying>(_onVideoPlaying);
  }

  final DiscoverRepository _repository;
  final String partnerId;

  /// Which video of the list this call plays (0, 1 or 2).
  final int videoIndex;

  /// This partner's videos, already fetched for this very call (a Discover
  /// video-icon tap checks them first): played without a second request.
  /// Null (incoming calls): fetched here.
  final PartnerVideosResponse? preloaded;

  /// The video URL exactly as the GET videos API sent it (before it is made
  /// playable), for the "watched" report.
  String? _sourceUrl;

  /// The "watched" report is sent once per call screen (one playback).
  bool _watchedReported = false;

  Future<void> _onStarted(
    VideoCallStarted event,
    Emitter<VideoCallState> emit,
  ) async {
    if (state.status == VideoCallStatus.loading) return;
    emit(const VideoCallState(status: VideoCallStatus.loading));
    try {
      final response =
          preloaded ?? await _repository.getPartnerVideos(partnerId);
      // A response for a different partner is never played.
      final otherPartner = response.id.isNotEmpty && response.id != partnerId;
      final url = otherPartner ? null : response.callVideoUrl(videoIndex);
      if (kDebugMode) {
        debugPrint(
          '[VIDEO CALL] partner=$partnerId index=$videoIndex '
          '${preloaded != null ? '(response from the call attempt)' : '(fetched by the call screen)'}\n'
          '[VIDEO CALL] response: _id=${response.id} video=${response.video} '
          'videos=${response.videos}\n'
          '[VIDEO CALL] extracted playable URL: ${url ?? '(none)'}'
          '${otherPartner ? ' - response is for another partner' : ''}',
        );
      }
      if (url != null) {
        _sourceUrl =
            response.video ??
            (videoIndex >= 0 && videoIndex < response.videos.length
                ? response.videos[videoIndex]
                : null);
      }
      emit(
        url == null
            ? const VideoCallState(
                status: VideoCallStatus.failure,
                errorMessage: 'No video for this partner.',
              )
            : VideoCallState(status: VideoCallStatus.ready, videoUrl: url),
      );
    } catch (e) {
      emit(
        VideoCallState(
          status: VideoCallStatus.failure,
          errorMessage: e is ApiException
              ? e.message
              : 'Something went wrong. Please try again.',
        ),
      );
    }
  }

  /// The partner's video started playing: report it in the background.
  /// Playback never waits for this request and its errors are ignored.
  void _onVideoPlaying(
    VideoCallVideoPlaying event,
    Emitter<VideoCallState> emit,
  ) {
    final url = _sourceUrl;
    if (_watchedReported || url == null) return;
    _watchedReported = true;
    unawaited(
      Future.sync(() => _repository.markVideoWatched(partnerId, url))
          .catchError((Object _) {}),
    );
  }
}
