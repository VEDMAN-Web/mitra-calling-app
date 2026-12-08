import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'guest_login_response.dart';
import 'guest_user_model.dart';

/// Answer of `POST /api/auth/email/otp/request` and `.../resend`:
/// `{message, email, expiresInMinutes}`.
class EmailOtpSent extends Equatable {
  const EmailOtpSent({this.message = '', this.expiresInMinutes});

  final String message;

  /// How long the code works (null when the server does not say).
  final int? expiresInMinutes;

  factory EmailOtpSent.fromJson(Object? json) {
    if (json is! Map) return const EmailOtpSent();
    final minutes = json['expiresInMinutes'];
    return EmailOtpSent(
      message: '${json['message'] ?? ''}',
      expiresInMinutes: minutes is num
          ? minutes.toInt()
          : int.tryParse('$minutes'),
    );
  }

  @override
  List<Object?> get props => [message, expiresInMinutes];
}

/// Answer of `POST /api/auth/email/otp/verify`:
/// `{token, user, isNewUser}` (the user is created on the first login).
class EmailLoginResponse extends Equatable {
  const EmailLoginResponse({
    required this.token,
    required this.user,
    this.isNewUser = false,
  });

  final String token;
  final GuestUserModel user;
  final bool isNewUser;

  /// Throws an [ApiException] when the body has no usable token.
  factory EmailLoginResponse.fromJson(Object? json) {
    // Same `{token, user}` rules as the guest login.
    final session = GuestLoginResponse.fromJson(json);
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    return EmailLoginResponse(
      token: session.token,
      user: session.user,
      isNewUser: json['isNewUser'] == true,
    );
  }

  @override
  List<Object?> get props => [token, user, isNewUser];
}
