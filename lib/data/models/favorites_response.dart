import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'profile_model.dart';

/// Body of `GET /api/discover/favorites?page=&limit=`.
class FavoritesResponse extends Equatable {
  const FavoritesResponse({
    required this.page,
    required this.limit,
    required this.profiles,
    this.total,
  });

  final int page;
  final int limit;

  /// Number of favorites on the server (all pages). Null if not sent.
  final int? total;
  final List<ProfileModel> profiles;

  /// More pages exist when this page does not reach [total]. Without a
  /// total, a full page is taken to mean there may be more.
  bool get hasMore {
    if (limit <= 0) return false;
    final total = this.total;
    return total != null ? page * limit < total : profiles.length >= limit;
  }

  factory FavoritesResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final profiles = json['profiles'];
    return FavoritesResponse(
      page: ProfileModel.parseInt(json['page']) ?? 1,
      limit: ProfileModel.parseInt(json['limit']) ?? 0,
      total: ProfileModel.parseInt(json['total']),
      profiles: profiles is List
          ? [
              for (final item in profiles)
                if (item is Map)
                  ProfileModel.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'page': page,
    'limit': limit,
    'total': total,
    'profiles': [for (final p in profiles) p.toJson()],
  };

  @override
  List<Object?> get props => [page, limit, total, profiles];
}
