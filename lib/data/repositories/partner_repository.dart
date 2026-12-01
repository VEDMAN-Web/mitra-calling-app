import '../../core/network/api_client.dart';
import '../../core/storage/session_storage.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/json_parsing.dart';
import '../models/earnings_models.dart';
import '../models/gift_record.dart';
import '../models/id_document_type.dart';
import '../models/paginated_list.dart';
import '../models/partner_profile.dart';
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
    String? avatarPath,
  }) async {
    final fields = {
      'name': name.trim(),
      'languages': languages,
      'bio': bio.trim(),
    };
    final body = avatarPath == null
        ? await _api.updateMe(fields)
        : await _api.updateMeWithAvatar(fields, avatarPath);
    final updated = _partnerFrom(body);
    // Some responses omit fields; fall back to a fresh read.
    return updated.id.isEmpty ? fetchProfile() : _cache(updated);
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

  /// Returns the availability the server settled on.
  Future<bool> setOnline(bool online) async {
    final json = Json.map(await _api.setAvailability(online));
    final partner = Json.map(json['partner']);
    return Json.boolean(
      json['isOnline'] ?? partner['isOnline'],
      fallback: online,
    );
  }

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

  /// Gifts the user sends during a live call with [caller].
  ///
  /// Live gifts arrive over the realtime (Socket.io) channel, which has no
  /// REST endpoint; this sample event keeps the call screen's gift toast
  /// working until that channel is connected.
  Stream<GiftRecord> liveCallGifts(String caller) => Stream.fromFuture(
    Future.delayed(
      const Duration(seconds: 2),
      () => GiftRecord(
        id: 'live',
        name: 'Sticker',
        emoji: '🎁',
        from: caller,
        valueDiamonds: 100,
        bonus: 50,
      ),
    ),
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
