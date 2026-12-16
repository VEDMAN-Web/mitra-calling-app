import '../../core/constants/app_strings.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/api_service.dart';
import '../../core/network/chat_socket_service.dart';
import '../models/call_eligibility_response.dart';
import '../models/call_token.dart';
import '../models/discover_response.dart';
import '../models/favorites_response.dart';
import '../models/partner_details_response.dart';
import '../models/partner_videos_response.dart';
import '../models/reel_model.dart';

/// Outcome sent to the call-log API (`status`).
enum CallLogStatus { answer, reject }

/// Who started the call, sent to the call-log API (`callerRole`): [user]
/// tapped the Call icon, [partner] called the user (incoming call).
enum CallerRole { user, partner }

class DiscoverRepository {
  DiscoverRepository({
    required ApiService apiService,
    ChatSocketService? socket,
  }) : _api = apiService,
       _socket = socket;

  final ApiService _api;

  /// The app's chat socket, for live partner status. Null (tests): none.
  final ChatSocketService? _socket;

  /// `partner:status_changed`: partners going online / offline, live.
  Stream<PartnerStatusChange> get partnerStatusChanges =>
      _socket?.partnerStatus ?? const Stream.empty();

  /// The socket came back after a drop: status changes in between were
  /// not replayed, so lists should be read again.
  Stream<void> get reconnected => _socket?.reconnected ?? const Stream.empty();

  /// `GET /api/discover?limit=&isVip=`. [isVip] excludes VIP-flagged
  /// profiles from the Exclusive list. The response has no page or cursor:
  /// the server decides what each call returns. [page] is only sent when a
  /// caller passes it. Throws `ApiException` on failure. The Bearer token is
  /// attached by the Dio interceptor.
  Future<DiscoverResponse> getProfiles({
    int? page,
    int limit = 10,
    bool? isVip,
  }) async {
    final response = await _api.get(
      ApiEndpoints.discover,
      queryParameters: {'limit': limit, 'isVip': ?isVip, 'page': ?page},
    );
    return DiscoverResponse.fromJson(response.data);
  }

  /// `GET /api/discover/reels?limit=`: the next batch of reels. The
  /// response has no page or cursor: the server decides what each call
  /// returns. Throws `ApiException` on failure.
  Future<ReelsResponse> getReels({int limit = 10}) async {
    final response = await _api.get(
      ApiEndpoints.reels,
      queryParameters: {'limit': limit},
    );
    return ReelsResponse.fromJson(response.data, limit: limit);
  }

  /// `GET /api/discover/{partnerId}`: one partner's full profile.
  /// Throws `ApiException` on failure.
  Future<PartnerDetailsResponse> getPartnerDetails(String partnerId) async {
    final response = await _api.get(ApiEndpoints.partnerDetails(partnerId));
    return PartnerDetailsResponse.fromJson(response.data);
  }

  /// `GET /api/discover/{partnerId}/videos`: the partner's call videos.
  /// Throws `ApiException` on failure.
  Future<PartnerVideosResponse> getPartnerVideos(String partnerId) async {
    final response = await _api.get(ApiEndpoints.partnerVideos(partnerId));
    return PartnerVideosResponse.fromJson(response.data);
  }

  /// `GET /api/discover/{partnerId}/videos/fallback`: the partner's next
  /// unwatched video, ignoring the real-call check. Used when the partner
  /// is on a call or did not answer. Throws `ApiException` on failure.
  Future<PartnerVideosResponse> getPartnerVideosFallback(
    String partnerId,
  ) async {
    final response = await _api.get(
      ApiEndpoints.partnerVideosFallback(partnerId),
    );
    return PartnerVideosResponse.fromJson(response.data);
  }

  /// `POST /api/discover/{partnerId}/videos/watched` with `{url}`: the
  /// partner's video [url] (as sent by [getPartnerVideos]) was watched.
  /// Throws `ApiException` on failure.
  Future<void> markVideoWatched(String partnerId, String url) async {
    await _api.post(
      ApiEndpoints.partnerVideoWatched(partnerId),
      data: {'url': url},
    );
  }

  /// `POST /api/chats/{partnerId}/call-log` with
  /// `{status, callerRole, durationSeconds}`: one call's outcome.
  /// Throws `ApiException` on failure.
  Future<void> logCall(
    String partnerId, {
    required CallLogStatus status,
    required CallerRole callerRole,
    required int durationSeconds,
  }) async {
    await _api.post(
      ApiEndpoints.callLog(partnerId),
      data: {
        'status': status.name,
        'callerRole': callerRole.name,
        'durationSeconds': durationSeconds,
      },
    );
  }

  /// The profiles the user favorited. Throws `ApiException` on failure.
  Future<FavoritesResponse> getFavorites({int page = 1, int limit = 10}) async {
    final response = await _api.get(
      ApiEndpoints.favorites,
      queryParameters: {'page': page, 'limit': limit},
    );
    return FavoritesResponse.fromJson(response.data);
  }

  /// Toggles the favorite flag and returns the new state reported by the
  /// server. Throws `ApiException` on failure.
  Future<bool> toggleFavorite(String profileId) async {
    final response = await _api.post(ApiEndpoints.favorite(profileId));
    final data = response.data;
    final isFavorited = data is Map ? data['isFavorited'] : null;
    if (isFavorited is! bool) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    return isFavorited;
  }

  /// `POST /api/calls/check-eligibility` with `{partnerId}`: whether the
  /// user has enough diamonds for a call with that partner.
  /// Throws `ApiException` on failure.
  Future<CallEligibilityResponse> checkCallEligibility(
    String partnerId,
  ) async {
    final response = await _api.post(
      ApiEndpoints.checkCallEligibility,
      data: {'partnerId': partnerId},
    );
    return CallEligibilityResponse.fromJson(response.data);
  }

  /// `POST /api/calls/agora-token` with `{partnerId}`: the channel and token
  /// for the connection behind a partner's video.
  /// Throws `ApiException` on failure.
  Future<CallToken> getCallToken(String partnerId) async {
    final response = await _api.post(
      ApiEndpoints.callToken,
      data: {'partnerId': partnerId},
    );
    return CallToken.fromJson(response.data);
  }

  /// `POST /api/calls/agora-publisher/stop` with `{callId}`: the call is
  /// over. Throws `ApiException` on failure.
  Future<void> stopPublisher(String callId) async {
    await _api.post(ApiEndpoints.stopPublisher, data: {'callId': callId});
  }
}
