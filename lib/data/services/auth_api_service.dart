import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';

/// Partner Auth endpoints. All are public (no Bearer token) except logout.
class AuthApiService {
  const AuthApiService(this._client);

  final ApiClient _client;

  Future<dynamic> requestEmailOtp(String email) => _client.post(
    ApiEndpoints.emailOtpRequest,
    data: {'email': email},
    auth: false,
  );

  Future<dynamic> resendEmailOtp(String email) => _client.post(
    ApiEndpoints.emailOtpResend,
    data: {'email': email},
    auth: false,
  );

  Future<dynamic> verifyEmailOtp(String email, String otp) => _client.post(
    ApiEndpoints.emailOtpVerify,
    data: {'email': email, 'otp': otp},
    auth: false,
  );

  /// Ends the session on the server; sent with the Bearer token.
  Future<dynamic> logout() => _client.post(ApiEndpoints.logout);

  /// Permanently deletes the partner account; sent with the Bearer token.
  Future<dynamic> deleteAccount() => _client.delete(ApiEndpoints.me);
}
