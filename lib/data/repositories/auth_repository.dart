import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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

  static const MethodChannel _appChannel = MethodChannel(
    'com.crushcall.realvideo/app',
  );
  static const Set<String> _invalidDeviceIds = {
    'null',
    'undefined',
    'unknown',
    'none',
    '0',
  };

  /// Returns a persistent device identifier (Android `ANDROID_ID`, iOS
  /// Keychain UUID), or `null` when unavailable / invalid.
  Future<String?> _getPersistentDeviceId() async {
    if (kIsWeb) return null;
    try {
      final raw = await _appChannel.invokeMethod<String>('getDeviceId');
      final id = raw?.trim();
      if (id == null || id.length < 8 || id.length > 128) return null;
      if (_invalidDeviceIds.contains(id.toLowerCase())) return null;
      return id;
    } catch (_) {
      return null;
    }
  }

  /// Guest login: calls the API with persistent [deviceId] (so returning
  /// guests restore the same account on 200 OK or create a new one on 201)
  /// and persists the returned token. Throws `ApiException` on any failure
  /// (including 409 Conflict if the device is linked to a registered account).
  Future<GuestLoginResponse> quickLogin() async {
    debugPrint(
      '[AUTH_DEBUG] POST /api/auth/guest called '
      '(hasToken=${_tokenManager.hasToken}, userId=${_tokenManager.userId}, '
      'isGuest=${_tokenManager.isGuest})\n${StackTrace.current}',
    );
    final deviceId = await _getPersistentDeviceId();
    final response = await _api.post(
      ApiEndpoints.guestLogin,
      data: deviceId == null ? null : {'deviceId': deviceId},
    );
    final session = GuestLoginResponse.fromJson(response.data);
    final raw = response.data;
    final isNewUser = raw is Map && raw['isNewUser'] is bool
        ? raw['isNewUser'] as bool
        : true;
    await _tokenManager.saveSession(
      token: session.token,
      userId: session.user.id,
      isGuest: session.user.isGuest,
      isNewUser: session.user.freeCallAvailable || isNewUser,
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
    final deviceId = await _getPersistentDeviceId();
    final response = await _api.post(
      ApiEndpoints.emailOtpVerify,
      data: {'email': email, 'otp': otp, 'deviceId': ?deviceId},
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
    debugPrint(
      '[AUTH_DEBUG] POST /api/auth/logout called '
      '(userId=${_tokenManager.userId}, isGuest=${_tokenManager.isGuest})\n'
      '${StackTrace.current}',
    );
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
