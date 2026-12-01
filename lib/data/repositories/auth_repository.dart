import '../../core/network/api_client.dart';
import '../../core/storage/session_storage.dart';
import '../../core/utils/json_parsing.dart';
import '../models/auth_session.dart';
import '../models/partner_profile.dart';
import '../services/auth_api_service.dart';

/// Login (phone or email OTP), session persistence and logout.
class AuthRepository {
  AuthRepository({required this._api, required this._storage});

  factory AuthRepository.fromClient(ApiClient client, SessionStorage storage) =>
      AuthRepository(api: AuthApiService(client), storage: storage);

  final AuthApiService _api;
  final SessionStorage _storage;

  static const String countryCode = '+91';

  /// "9876543210" → "+919876543210".
  static String toE164(String mobile) =>
      mobile.startsWith('+') ? mobile : '$countryCode$mobile';

  bool get isLoggedIn => _storage.hasSession;

  /// Last partner saved on this device, if any.
  PartnerProfile? get cachedPartner {
    final json = _storage.partnerJson;
    return json == null ? null : PartnerProfile.fromJson(json);
  }

  Future<void> requestOtp(String phone) => _api.requestOtp(toE164(phone));

  Future<void> resendOtp(String phone) => _api.resendOtp(toE164(phone));

  Future<AuthSession> verifyOtp(String phone, String otp) async =>
      _saveSession(await _api.verifyOtp(toE164(phone), otp));

  Future<void> requestEmailOtp(String email) => _api.requestEmailOtp(email);

  Future<void> resendEmailOtp(String email) => _api.resendEmailOtp(email);

  Future<AuthSession> verifyEmailOtp(String email, String otp) async =>
      _saveSession(await _api.verifyEmailOtp(email, otp));

  /// Logs out on the server, then clears the saved session.
  ///
  /// If the request fails it throws and the session is kept.
  Future<void> logout() async {
    await _api.logout();
    await _storage.clear();
  }

  Future<AuthSession> _saveSession(Object? body) async {
    final session = AuthSession.fromJson(Json.map(body));
    await _storage.saveToken(session.token);
    await _storage.savePartnerJson(session.partner.toJson());
    return session;
  }
}
