import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'profile_model.dart';

/// Body of `GET /api/discover?page=&limit=`.
class DiscoverResponse extends Equatable {
  const DiscoverResponse({
    this.page = 1,
    required this.limit,
    required this.profiles,
    bool? hasMore,
  }) : _hasMore = hasMore;

  final int page;
  final int limit;
  final List<ProfileModel> profiles;

  final bool? _hasMore;

  /// The server's `hasMore`; if it is missing, a full page means there may
  /// be more.
  bool get hasMore => _hasMore ?? (limit > 0 && profiles.length >= limit);

  factory DiscoverResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final profiles = json['profiles'];
    return DiscoverResponse(
      page: ProfileModel.parseInt(json['page']) ?? 1,
      limit: ProfileModel.parseInt(json['limit']) ?? 0,
      hasMore: json['hasMore'] is bool ? json['hasMore'] as bool : null,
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
    'hasMore': hasMore,
    'profiles': [for (final p in profiles) p.toJson()],
  };

  @override
  List<Object?> get props => [page, limit, profiles, hasMore];
}
