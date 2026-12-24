import '../../core/constants/app_strings.dart';
import '../../core/network/api_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/chat_log.dart';
import 'diamond_balance_response.dart';

/// Body of `POST /api/calls/agora-token`:
/// `{callId, channel, token, uid?, publisherUid?, videoUrl?, isDirectVideo?,
/// allVideosWatched?, remainingVideos?, intervalSeconds?}`
/// (`channelName` / `rtcToken` also read).
/// Without a `uid`, the server's `uidFromId(userId)` is used.
class CallToken {
  const CallToken({
    required this.channel,
    required this.token,
    this.uid,
    this.publisherUid,
    this.callId,
    this.videoUrl,
    this.isDirectVideo = false,
    this.allVideosWatched = false,
    this.remainingVideos,
    this.intervalSeconds,
    this.isFreeTrial = false,
    this.freeCallSeconds = 0,
    this.diamondBalance,
    this.showTimer,
    this.lowDiamondThreshold,
  });

  final String channel;
  final String token;
  final int? uid;

  /// Legacy uid the backend's video publisher joined [channel] with.
  final int? publisherUid;

  /// The server's record of this call, for `call:joined` (starts billing) and
  /// for ending the call.
  final String? callId;

  /// Direct HTTPS URL of the partner's next unwatched video returned by
  /// `POST /api/calls/agora-token`.
  final String? videoUrl;

  /// When true (or when [videoUrl] is non-empty), Flutter plays [videoUrl]
  /// directly via `video_player` while holding Agora RTC in the background,
  /// rather than waiting for an Agora remote publisher (`publisherUid`).
  final bool isDirectVideo;

  /// Whether all of the partner's videos have now been watched; when true,
  /// the partner profile is archived and Discover refreshed once the call ends.
  final bool allVideosWatched;

  /// Count of unwatched videos left for this partner after this call.
  final int? remainingVideos;

  /// Billing/tick interval returned by the server for `call:joined`.
  final int? intervalSeconds;

  /// True when the server grants the new-user 30s free trial for this call.
  final bool isFreeTrial;

  /// Duration of the free trial window returned by the server (e.g. 30, or 0).
  final int freeCallSeconds;

  /// Current user diamond balance returned by `POST /api/calls/agora-token`.
  final int? diamondBalance;

  /// Explicit timer visibility flag from backend (`false` when balance > 100).
  final bool? showTimer;

  /// Low-diamond warning threshold returned by backend (default 20).
  final int? lowDiamondThreshold;

  /// True when this token should use Direct Video playback + background Agora.
  bool get usesDirectVideo =>
      isDirectVideo || (videoUrl != null && videoUrl!.isNotEmpty);

  factory CallToken.fromJson(Object? json) {
    if (json is Map) {
      final channel = json['channel'] ?? json['channelName'];
      final token = json['token'] ?? json['rtcToken'];
      final uid = json['uid'];
      final publisherUid = json['publisherUid'];
      final callId = json['callId'];
      final rawVideoUrl = json['videoUrl'];
      final videoUrl = rawVideoUrl is String && rawVideoUrl.trim().isNotEmpty
          ? ApiConfig.resolveUrl(rawVideoUrl)
          : null;
      final remainingVideos = json['remainingVideos'];
      final intervalSeconds = json['intervalSeconds'];
      final rawFreeSeconds = json['freeCallSeconds'];
      final freeCallSeconds = rawFreeSeconds is num
          ? rawFreeSeconds.toInt()
          : (int.tryParse('$rawFreeSeconds') ?? 0);
      final isFreeTrial = json['isFreeTrial'] == true || freeCallSeconds > 0;
      final diamondBalance = readDiamondBalance(json);
      final showTimer = json['showTimer'] is bool
          ? json['showTimer'] as bool
          : null;
      final rawThreshold = json['lowDiamondThreshold'];
      final lowDiamondThreshold = rawThreshold is num
          ? rawThreshold.toInt()
          : int.tryParse('$rawThreshold');
      if (channel is String &&
          channel.isNotEmpty &&
          token is String &&
          token.isNotEmpty) {
        return CallToken(
          channel: channel,
          token: token,
          uid: uid is num ? uid.toInt() : null,
          publisherUid: publisherUid is num ? publisherUid.toInt() : null,
          callId: callId is String && callId.isNotEmpty ? callId : null,
          videoUrl: videoUrl,
          isDirectVideo: json['isDirectVideo'] == true,
          allVideosWatched: json['allVideosWatched'] == true,
          remainingVideos: remainingVideos is num
              ? remainingVideos.toInt()
              : int.tryParse('$remainingVideos'),
          intervalSeconds: intervalSeconds is num
              ? intervalSeconds.toInt()
              : int.tryParse('$intervalSeconds'),
          isFreeTrial: isFreeTrial,
          freeCallSeconds: freeCallSeconds > 0
              ? freeCallSeconds
              : (isFreeTrial ? 30 : 0),
          diamondBalance: diamondBalance,
          showTimer: showTimer,
          lowDiamondThreshold: lowDiamondThreshold != null &&
                  lowDiamondThreshold > 0
              ? lowDiamondThreshold
              : null,
        );
      }
    }
    // Field names only, never their values: one of them is the token.
    ChatLog.fakeCall(
      'Agora token API response not understood, fields: '
      '${json is Map ? json.keys.join(', ') : json.runtimeType}',
    );
    throw ApiException(
      AppStrings.unexpectedServerResponse,
      type: ApiErrorType.parsing,
    );
  }
}
