import '../../core/constants/app_strings.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/storage/session_storage.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/json_parsing.dart';
import '../models/blocked_user.dart';
import '../models/earnings_models.dart';
import '../models/gift_record.dart';
import '../models/id_document_type.dart';
import '../models/paginated_list.dart';
import '../models/partner_profile.dart';
import '../models/partner_user.dart';
import '../services/partner_api_service.dart';

/// Partner profile, verification, availability and earnings.
class PartnerRepository {
  PartnerRepository({required this._api, required this._storage});

  factory PartnerRepository.fromClient(
    ApiClient client,
    SessionStorage storage,
  ) => PartnerRepository(api: PartnerApiService(client), storage: storage);

  final PartnerApiService _api;
  final SessionStorage _storage;

  /// Languages a partner can pick on the profile form.
  static const List<String> availableLanguages = [
    'Hindi',
    'English',
    'Gujarati',
  ];

  Future<PartnerProfile> fetchProfile() async =>
      _cache(_partnerFrom(await _api.getMe()));

  /// Saves the editable fields. [avatarPath] uploads a new photo.
  Future<PartnerProfile> updateProfile({
    required String name,
    required List<String> languages,
    required String bio,
    int? age,
    String? avatarPath,
    void Function(int sent, int total)? onAvatarProgress,
  }) async {
    final fields = {
      'name': name.trim(),
      'languages': languages,
      'bio': bio.trim(),
      'age': ?age,
    };
    try {
      final body = avatarPath == null
          ? await _api.updateMe(fields)
          : await _api.updateMeWithAvatar(
              fields,
              avatarPath,
              onSendProgress: onAvatarProgress,
            );
      final updated = _partnerFrom(body);
      // Some responses omit fields; fall back to a fresh read.
      return updated.id.isEmpty ? await fetchProfile() : await _cache(updated);
    } on ApiException catch (e) {
      if (e.isContentRejected &&
          e.message == ApiException.contentRejectedFallbackMessage) {
        throw ApiException(
          AppStrings.photoNotAllowed,
          type: e.type,
          statusCode: e.statusCode,
        );
      }
      rethrow;
    }
  }

  /// Uploads the short preview clip shown on the partner's card. The
  /// server accepts it and starts encoding in the background; returns its
  /// processing status (normally `PROCESSING` — not live until
  /// [previewVideoStatus] later reports `READY`).
  Future<String> uploadPreviewVideo(
    String path, {
    void Function(int sent, int total)? onProgress,
  }) async {
    try {
      final body = await _api.uploadPreviewVideo(
        path,
        onSendProgress: onProgress,
      );
      return _previewStatusFrom(body) ?? 'PROCESSING';
    } on ApiException catch (e) {
      if (e.isContentRejected &&
          e.message == ApiException.contentRejectedFallbackMessage) {
        throw ApiException(
          AppStrings.videoNotAllowed,
          type: e.type,
          statusCode: e.statusCode,
        );
      }
      rethrow;
    }
  }

  /// The preview clip's current encoding status
  /// (`UPLOADING`/`PROCESSING`/`READY`/`FAILED`), read fresh from the
  /// partner's own record.
  Future<String?> fetchPreviewVideoStatus() async =>
      _previewStatusFrom(await _api.getMe());

  /// The status may sit at the top level or inside the `partner` object.
  static String? _previewStatusFrom(Object? body) {
    final map = Json.map(body);
    return Json.string(map['previewVideoStatus']) ??
        Json.string(Json.map(map['partner'])['previewVideoStatus']);
  }

  /// Replaces the partner's profile videos (up to 3). If any video is
  /// rejected with 422, the whole request fails and nothing is saved.
  Future<void> uploadProfileVideos(
    List<String> paths, {
    void Function(int sent, int total)? onProgress,
  }) async {
    try {
      await _api.uploadProfileVideos(paths, onSendProgress: onProgress);
    } on ApiException catch (e) {
      if (e.isContentRejected) {
        throw ApiException(
          AppStrings.multiVideoNotAllowed(e.message),
          type: e.type,
          statusCode: e.statusCode,
        );
      }
      rethrow;
    }
  }

  /// Adds one reel (video) to the partner's profile.
  Future<void> uploadReel(
    String path, {
    void Function(int sent, int total)? onProgress,
  }) async {
    try {
      await _api.uploadReel(path, onSendProgress: onProgress);
    } on ApiException catch (e) {
      if (e.isContentRejected &&
          e.message == ApiException.contentRejectedFallbackMessage) {
        throw ApiException(
          AppStrings.videoNotAllowed,
          type: e.type,
          statusCode: e.statusCode,
        );
      }
      rethrow;
    }
  }

  /// Replaces the partner's gallery photos. The server requires 3 to 5.
  Future<void> uploadGalleryPhotos(
    List<String> paths, {
    void Function(int sent, int total)? onProgress,
  }) async {
    try {
      await _api.uploadGalleryAssets(paths, onSendProgress: onProgress);
    } on ApiException catch (e) {
      if (e.isContentRejected) {
        final msg = paths.length > 1
            ? AppStrings.multiPhotoNotAllowed(e.message)
            : (e.message == ApiException.contentRejectedFallbackMessage
                  ? AppStrings.photoNotAllowed
                  : e.message);
        throw ApiException(msg, type: e.type, statusCode: e.statusCode);
      }
      rethrow;
    }
  }

  /// Users this partner has blocked, newest first as the server sends them.
  Future<List<BlockedUser>> fetchBlockedUsers() async {
    final body = Json.map(await _api.getBlocks());
    return [
      for (final item in Json.list(body['blocks']))
        BlockedUser.fromJson(Json.map(item)),
    ];
  }

  Future<void> blockUser(String userId) async {
    await _api.blockUser(userId);
  }

  Future<void> unblockUser(String userId) async {
    await _api.unblockUser(userId);
  }

  Future<void> reportUser({
    required String userId,
    required ReportReason reason,
    String? note,
  }) async {
    await _api.reportUser(
      userId: userId,
      reason: reason.apiValue,
      note: note?.trim(),
    );
  }

  /// Uploads the ID and selfie; the status becomes in_review.
  Future<void> submitVerification({
    required IdDocumentType idType,
    required String idImagePath,
    required String selfieImagePath,
  }) async {
    await _api.submitVerification(
      idType: idType.apiValue,
      idImagePath: idImagePath,
      selfieImagePath: selfieImagePath,
    );
    final cached = _storage.partnerJson;
    if (cached != null) {
      await _storage.savePartnerJson({
        ...cached,
        'verificationStatus': VerificationStatus.inReview.apiValue,
      });
    }
  }

  /// Returns the availability the server settled on. If the reply doesn't
  /// say, the real status is fetched rather than assumed.
  Future<bool> setOnline(bool online) async {
    final json = Json.map(await _api.setAvailability(online));
    final reported = json['isOnline'] ?? Json.map(json['partner'])['isOnline'];
    if (reported is bool) return reported;
    return (await fetchDashboard()).isOnline;
  }

  /// Today's status as the server has it (e.g. after being switched offline
  /// while disconnected).
  Future<DashboardSummary> fetchStatus() => fetchDashboard();

  Future<DashboardSummary> fetchDashboard() async =>
      DashboardSummary.fromJson(Json.map(await _api.getDashboard()));

  Future<PayoutSummary> fetchPayout({DateTime? date}) async =>
      PayoutSummary.fromJson(
        Json.map(
          await _api.getPayout(
            date: date == null ? null : Formatters.apiDate(date),
          ),
        ),
      );

  Future<GiftSummary> fetchGiftSummary({DateTime? date}) async =>
      GiftSummary.fromJson(
        Json.map(
          await _api.getGiftSummary(
            date: date == null ? null : Formatters.apiDate(date),
          ),
        ),
      );

  Future<PaginatedList<GiftRecord>> fetchGifts({
    int page = 1,
    int limit = 20,
  }) async => PaginatedList.fromJson(
    await _api.getGifts(page: page, limit: limit),
    itemsKey: 'transactions',
    itemFromJson: GiftRecord.fromJson,
    fallbackPage: page,
    fallbackLimit: limit,
  );

  /// Users the partner can call (Users tab grid).
  Future<PaginatedList<PartnerUser>> fetchUsers({
    int page = 1,
    int limit = 20,
  }) async => PaginatedList.fromJson(
    await _api.getUsers(page: page, limit: limit),
    itemsKey: 'users',
    itemFromJson: PartnerUser.fromJson,
    fallbackPage: page,
    fallbackLimit: limit,
  );

  PartnerProfile _partnerFrom(Object? body) {
    final json = Json.map(body);
    final partner = json['partner'];
    return PartnerProfile.fromJson(partner is Map ? Json.map(partner) : json);
  }

  Future<PartnerProfile> _cache(PartnerProfile profile) async {
    await _storage.savePartnerJson(profile.toJson());
    return profile;
  }
}
