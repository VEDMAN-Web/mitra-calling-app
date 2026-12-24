import 'package:dio/dio.dart' show ProgressCallback;

import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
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
    String avatarPath, {
    ProgressCallback? onSendProgress,
  }) => _client.multipart(
    ApiEndpoints.me,
    method: 'PATCH',
    fields: fields,
    files: [UploadFile(field: 'avatar', path: avatarPath)],
    onSendProgress: onSendProgress,
    sendTimeout: ApiConfig.photoUploadTimeout,
    receiveTimeout: ApiConfig.photoUploadTimeout,
  );

  /// One short clip, field `previewVideo`. The server checks it and starts
  /// encoding; the response says processing has started.
  Future<dynamic> uploadPreviewVideo(
    String path, {
    ProgressCallback? onSendProgress,
  }) => _client.multipart(
    ApiEndpoints.previewVideo,
    files: [
      UploadFile(
        field: 'previewVideo',
        path: path,
        contentType: _videoMimeType(path),
      ),
    ],
    onSendProgress: onSendProgress,
    sendTimeout: ApiConfig.videoUploadTimeout,
    receiveTimeout: ApiConfig.videoUploadTimeout,
  );

  /// Gallery videos can have an unusual or missing extension, which would
  /// make the upload go out as `application/octet-stream` and be rejected.
  static String _videoMimeType(String path) {
    final ext = path.contains('.') ? path.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'mov' => 'video/quicktime',
      '3gp' => 'video/3gpp',
      'webm' => 'video/webm',
      'mkv' => 'video/x-matroska',
      _ => 'video/mp4',
    };
  }

  /// Deletes the partner's preview video (`DELETE /partners/me/preview-video`).
  Future<dynamic> deletePreviewVideo() =>
      _client.delete(ApiEndpoints.previewVideo);

  /// Fetches the partner's uploaded profile videos in 0-based upload order.
  Future<dynamic> getProfileVideos() => _client.get(ApiEndpoints.videos);

  /// Uploads one profile video (`POST /partners/me/videos`, field `video`).
  Future<dynamic> uploadProfileVideo(
    String path, {
    ProgressCallback? onSendProgress,
  }) => _client.multipart(
    ApiEndpoints.videos,
    files: [
      UploadFile(
        field: 'video',
        path: path,
        contentType: _videoMimeType(path),
      ),
    ],
    onSendProgress: onSendProgress,
    sendTimeout: ApiConfig.videoUploadTimeout,
    receiveTimeout: ApiConfig.videoUploadTimeout,
  );

  /// Removes the profile video at the 0-based [index] in upload order.
  Future<dynamic> deleteProfileVideo(int index) =>
      _client.delete(ApiEndpoints.videoAt(index));

  /// Fetches admin-configured upload size limits in MB.
  Future<dynamic> getUploadLimits() => _client.get(ApiEndpoints.uploadLimits);

  /// Uploads profile videos one at a time (`POST /partners/me/videos`, field
  /// `video`). Each request appends a video without deleting existing ones.
  Future<void> uploadProfileVideos(
    List<String> paths, {
    void Function(int sent, int total)? onSendProgress,
  }) async {
    for (var i = 0; i < paths.length; i++) {
      await uploadProfileVideo(
        paths[i],
        onSendProgress: onSendProgress == null
            ? null
            : (sent, total) => onSendProgress(
                i * 1000 + (total <= 0 ? 0 : (sent * 1000 ~/ total)),
                paths.length * 1000,
              ),
      );
    }
  }

  /// Adds one reel: `multipart/form-data`, video file in field `reel`.
  Future<dynamic> uploadReel(String path, {ProgressCallback? onSendProgress}) =>
      _client.multipart(
        ApiEndpoints.reels,
        files: [
          UploadFile(
            field: 'reel',
            path: path,
            contentType: _videoMimeType(path),
          ),
        ],
        onSendProgress: onSendProgress,
        sendTimeout: ApiConfig.videoUploadTimeout,
        receiveTimeout: ApiConfig.videoUploadTimeout,
      );

  /// Uploads gallery photos. The endpoint takes one file per request,
  /// field `asset`, so each photo is its own POST. [onSendProgress] reports
  /// progress across all of them.
  Future<void> uploadGalleryAssets(
    List<String> paths, {
    void Function(int sent, int total)? onSendProgress,
  }) async {
    for (var i = 0; i < paths.length; i++) {
      await _client.multipart(
        ApiEndpoints.assets,
        files: [UploadFile(field: 'asset', path: paths[i])],
        sendTimeout: ApiConfig.photoUploadTimeout,
        receiveTimeout: ApiConfig.photoUploadTimeout,
        onSendProgress: onSendProgress == null
            ? null
            : (sent, total) => onSendProgress(
                i * 1000 + (total <= 0 ? 0 : (sent * 1000 ~/ total)),
                paths.length * 1000,
              ),
      );
    }
  }

  // Partner Safety

  /// Users I have blocked.
  Future<dynamic> getBlocks() => _client.get(ApiEndpoints.blocks);

  /// Blocks a user (idempotent).
  Future<dynamic> blockUser(String userId) =>
      _client.post(ApiEndpoints.block(userId));

  Future<dynamic> unblockUser(String userId) =>
      _client.delete(ApiEndpoints.block(userId));

  /// Files a safety report: `{userId, reason, note?}`.
  Future<dynamic> reportUser({
    required String userId,
    required String reason,
    String? note,
  }) => _client.post(
    ApiEndpoints.reports,
    data: {
      'userId': userId,
      'reason': reason,
      if (note != null && note.isNotEmpty) 'note': note,
    },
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
