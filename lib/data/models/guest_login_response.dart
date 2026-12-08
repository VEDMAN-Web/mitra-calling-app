import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'guest_user_model.dart';

/// Response of `POST /api/auth/guest`: `{ "token": "...", "user": {...} }`.
class GuestLoginResponse extends Equatable {
  const GuestLoginResponse({required this.token, required this.user});

  final String token;
  final GuestUserModel user;

  /// Throws an [ApiException] when the body has no usable token.
  factory GuestLoginResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final token = json['token'];
    if (token is! String || token.isEmpty) {
      throw ApiException(
        AppStrings.loginFailedNoToken,
        type: ApiErrorType.parsing,
      );
    }
    final user = json['user'];
    return GuestLoginResponse(
      token: token,
      user: GuestUserModel.fromJson(
        user is Map ? Map<String, dynamic>.from(user) : const {},
      ),
    );
  }

  Map<String, dynamic> toJson() => {'token': token, 'user': user.toJson()};

  @override
  List<Object?> get props => [token, user];
}
