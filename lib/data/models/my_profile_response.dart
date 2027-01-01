import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'guest_user_model.dart';

/// Response of `GET /api/users/me`:
/// `{ "user": {...}, "totalFavorites": 0, "blockedPartnerIds": [...] }`.
class MyProfileResponse extends Equatable {
  const MyProfileResponse({
    required this.user,
    this.totalFavorites = 0,
    this.blockedPartnerIds = const [],
  });

  final GuestUserModel user;
  final int totalFavorites;

  /// Partner IDs blocked by this user (either top-level or inside `user`).
  final List<String> blockedPartnerIds;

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
    final rawTopBlocked = json['blockedPartnerIds'];
    final topBlocked = rawTopBlocked is List
        ? [
            for (final id in rawTopBlocked)
              if (id != null && '$id'.trim().isNotEmpty) '$id'.trim(),
          ]
        : const <String>[];
    final resolvedBlocked = topBlocked.isNotEmpty
        ? topBlocked
        : user.blockedPartnerIds;
    final total = json['totalFavorites'];
    return MyProfileResponse(
      user: user.blockedPartnerIds == resolvedBlocked
          ? user
          : user.copyWith(blockedPartnerIds: resolvedBlocked),
      // Fall back to the list length if the count is missing.
      totalFavorites: total is num
          ? total.toInt()
          : (int.tryParse('$total') ?? user.favorites.length),
      blockedPartnerIds: resolvedBlocked,
    );
  }

  Map<String, dynamic> toJson() => {
    'user': user.toJson(),
    'totalFavorites': totalFavorites,
    'blockedPartnerIds': blockedPartnerIds,
  };

  @override
  List<Object?> get props => [user, totalFavorites, blockedPartnerIds];
}
