import 'package:dio/dio.dart' show ProgressCallback;

import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';

/// Partner Profile endpoints.
class PartnerApiService {
  const PartnerApiService(this._client);

  final ApiClient _client;

  Future<dynamic> getMe() => _client.get(ApiEndpoints.me);

  /// JSON update (no new photo).
  Future<dynamic> updateMe(Map<String, dynamic> body) =>
      _client.patch(ApiEndpoints.me, data: body);

  /// Multipart update carrying a new `avatar` file.
  Future<dynamic> updateMeWithAvatar(
    Map<String, dynamic> fields,
    String avatarPath,
  ) => _client.multipart(
    ApiEndpoints.me,
    method: 'PATCH',
    fields: fields,
    files: [UploadFile(field: 'avatar', path: avatarPath)],
  );

  /// One short clip, field `previewVideo`. The server accepts it and
  /// encodes it in the background; the response only says processing has
  /// started.
  Future<dynamic> uploadPreviewVideo(
    String path, {
    ProgressCallback? onSendProgress,
  }) => _client.multipart(
    ApiEndpoints.previewVideo,
    files: [UploadFile(field: 'previewVideo', path: path)],
    onSendProgress: onSendProgress,
  );

  /// Replaces the profile videos. Must be exactly 3, field `videos`.
  Future<dynamic> uploadProfileVideos(
    List<String> paths, {
    ProgressCallback? onSendProgress,
  }) => _client.multipart(
    ApiEndpoints.videos,
    files: [for (final p in paths) UploadFile(field: 'videos', path: p)],
    onSendProgress: onSendProgress,
  );

  /// Replaces the gallery. Must be 3 to 5, field `assets`.
  Future<dynamic> uploadGalleryAssets(
    List<String> paths, {
    ProgressCallback? onSendProgress,
  }) => _client.multipart(
    ApiEndpoints.assets,
    files: [for (final p in paths) UploadFile(field: 'assets', path: p)],
    onSendProgress: onSendProgress,
  );

  Future<dynamic> submitVerification({
    required String idType,
    required String idImagePath,
    required String selfieImagePath,
    String? name,
    int? age,
  }) => _client.multipart(
    ApiEndpoints.verification,
    fields: {'idType': idType, 'name': name, 'age': age},
    files: [
      UploadFile(field: 'idImage', path: idImagePath),
      UploadFile(field: 'selfieImage', path: selfieImagePath),
    ],
  );

  Future<dynamic> setAvailability(bool isOnline) =>
      _client.post(ApiEndpoints.availability, data: {'isOnline': isOnline});

  Future<dynamic> getDashboard() => _client.get(ApiEndpoints.dashboard);

  Future<dynamic> getPayout({String? date}) =>
      _client.get(ApiEndpoints.payout, query: {'date': date});

  Future<dynamic> getGiftSummary({String? date}) =>
      _client.get(ApiEndpoints.giftsSummary, query: {'date': date});

  Future<dynamic> getGifts({required int page, required int limit}) =>
      _client.get(ApiEndpoints.gifts, query: {'page': page, 'limit': limit});

  /// Users the partner can call, for the Users tab grid.
  Future<dynamic> getUsers({required int page, required int limit}) =>
      _client.get(ApiEndpoints.users, query: {'page': page, 'limit': limit});
}
