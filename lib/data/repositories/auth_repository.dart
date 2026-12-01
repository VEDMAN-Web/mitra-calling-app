import '../../core/network/api_endpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/api_service.dart';
import '../../core/network/token_manager.dart';
import '../models/guest_login_response.dart';

class AuthRepository {
  AuthRepository({
    required ApiService apiService,
    required TokenManager tokenManager,
  }) : _api = apiService,
       _tokenManager = tokenManager;

  final ApiService _api;
  final TokenManager _tokenManager;

  /// Guest login: calls the API and persists the returned token.
  /// Throws `ApiException` on any failure.
  Future<GuestLoginResponse> quickLogin() async {
    final response = await _api.post(ApiEndpoints.guestLogin);
    final session = GuestLoginResponse.fromJson(response.data);
    await _tokenManager.saveSession(
      token: session.token,
      userId: session.user.id,
      isGuest: session.user.isGuest,
    );
    return session;
  }

  /// A saved, unexpired login exists. An expired one is removed.
  Future<bool> hasSavedSession() async {
    if (_tokenManager.hasValidToken) return true;
    if (_tokenManager.hasToken) await _tokenManager.clearToken();
    return false;
  }

  /// Explicit logout: `POST /api/auth/logout` (the Bearer token is attached
  /// by the Dio interceptor), then the saved login (token, user id, guest
  /// flag) is removed from SharedPreferences, so a restart opens Login.
  /// A 401 means the server already ended this login: logged out too.
  /// Any other failure throws `ApiException` and keeps the login.
  Future<void> logout() async {
    try {
      await _api.post(ApiEndpoints.logout);
    } on ApiException catch (e) {
      if (e.statusCode != 401) rethrow;
    }
    await _tokenManager.clearToken();
  }
}
