import '../../core/constants/app_strings.dart';
import '../../core/network/chat_log.dart';
import '../../core/network/api_exception.dart';

/// Body of the token-only API. ASSUMED shape, matching the `call:start` ack's
/// names: `{callId, channel, token, uid?, publisherUid?}` (`channelName` / `rtcToken` also
/// read).
/// Without a `uid`, the server's `uidFromId(userId)` is used.
class CallToken {
  const CallToken({
    required this.channel,
    required this.token,
    this.uid,
    this.publisherUid,
    this.callId,
  });

  final String channel;
  final String token;
  final int? uid;

  /// The uid the backend's video publisher joins [channel] with.
  final int? publisherUid;

  /// The server's record of this call, for `call:joined` (starts billing) and
  /// for stopping the publisher.
  final String? callId;

  factory CallToken.fromJson(Object? json) {
    if (json is Map) {
      final channel = json['channel'] ?? json['channelName'];
      final token = json['token'] ?? json['rtcToken'];
      final uid = json['uid'];
      final publisherUid = json['publisherUid'];
      final callId = json['callId'];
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
