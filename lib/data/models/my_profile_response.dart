import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'guest_user_model.dart';

/// Response of `GET /api/users/me`: `{ "user": {...}, "totalFavorites": 0 }`.
class MyProfileResponse extends Equatable {
  const MyProfileResponse({required this.user, this.totalFavorites = 0});

  final GuestUserModel user;
  final int totalFavorites;

  factory MyProfileResponse.fromJson(Object? json) {
    if (json is! Map || json['user'] is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final user = GuestUserModel.fromJson(
      Map<String, dynamic>.from(json['user'] as Map),
    );
    final total = json['totalFavorites'];
    return MyProfileResponse(
      user: user,
      // Fall back to the list length if the count is missing.
      totalFavorites: total is num
          ? total.toInt()
          : (int.tryParse('$total') ?? user.favorites.length),
    );
  }

  Map<String, dynamic> toJson() => {
    'user': user.toJson(),
    'totalFavorites': totalFavorites,
  };

  @override
  List<Object?> get props => [user, totalFavorites];
}
