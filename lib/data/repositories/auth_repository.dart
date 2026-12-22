import '../../core/facebook/facebook_events.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/api_service.dart';
import '../../core/network/token_manager.dart';
import '../models/email_otp_models.dart';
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
    final raw = response.data;
    final isNewUser = raw is Map && raw['isNewUser'] is bool
        ? raw['isNewUser'] as bool
        : true;
    await _tokenManager.saveSession(
      token: session.token,
      userId: session.user.id,
      isGuest: session.user.isGuest,
      isNewUser: isNewUser,
    );
    return session;
  }

  /// `POST /api/auth/email/otp/request`: sends a login OTP to [email].
  /// Throws `ApiException` (the server's message, e.g. "A valid email is
  /// required", or a network error).
  Future<EmailOtpSent> requestEmailOtp(String email) async {
    final response = await _api.post(
      ApiEndpoints.emailOtpRequest,
      data: {'email': email},
    );
    return EmailOtpSent.fromJson(response.data);
  }

  /// `POST /api/auth/email/otp/resend`: a fresh OTP for [email] (the earlier
  /// one stops working).
  Future<EmailOtpSent> resendEmailOtp(String email) async {
    final response = await _api.post(
      ApiEndpoints.emailOtpResend,
      data: {'email': email},
    );
    return EmailOtpSent.fromJson(response.data);
  }

  /// `POST /api/auth/email/otp/verify`: logs in with the OTP and saves the
  /// session exactly like Quick Login (token, user id, guest flag).
  /// Throws `ApiException` ("Invalid or expired OTP", network errors...).
  Future<EmailLoginResponse> verifyEmailOtp(String email, String otp) async {
    final response = await _api.post(
      ApiEndpoints.emailOtpVerify,
      data: {'email': email, 'otp': otp},
    );
    final login = EmailLoginResponse.fromJson(response.data);
    final freeCallEligible =
        login.user.freeCallAvailable ||
        (!login.user.isGuest && login.isNewUser);
    await _tokenManager.saveSession(
      token: login.token,
      userId: login.user.id,
      isGuest: login.user.isGuest,
      isNewUser: freeCallEligible,
    );
    // The backend creates the account on the first OTP login.
    if (login.isNewUser) {
      FacebookEvents.instance.registrationCompleted('email');
    }
    return login;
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

  /// Permanently deletes the account: `DELETE /api/users/me` (Bearer token
  /// attached by the Dio interceptor). On success the saved login (token,
  /// user id, guest flag) is removed, exactly like [logout]. Any failure
  /// throws `ApiException` and keeps the login intact.
  Future<void> deleteAccount() async {
    await _api.delete(ApiEndpoints.myProfile);
    await _tokenManager.clearToken();
  }
}
