import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'guest_user_model.dart';

/// Response of `PATCH /api/users/me`: `{ "user": {...} }`.
class UpdateProfileResponse extends Equatable {
  const UpdateProfileResponse({required this.user});

  final GuestUserModel user;

  factory UpdateProfileResponse.fromJson(Object? json) {
    if (json is! Map || json['user'] is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    return UpdateProfileResponse(
      user: GuestUserModel.fromJson(
        Map<String, dynamic>.from(json['user'] as Map),
      ),
    );
  }

  Map<String, dynamic> toJson() => {'user': user.toJson()};

  @override
  List<Object?> get props => [user];
}
