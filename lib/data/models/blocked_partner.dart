import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_config.dart';
import '../../core/network/api_exception.dart';

/// One row from `GET /api/users/blocks`.
///
/// [name], [age] and [avatarUrl] can be null (for example, when the partner
/// account was deleted); UI renders placeholders and keeps Unblock enabled.
class BlockedPartner extends Equatable {
  const BlockedPartner({
    required this.partnerId,
    this.name,
    this.age,
    this.avatarUrl,
    this.blockedAt,
  });

  final String partnerId;
  final String? name;
  final int? age;
  final String? avatarUrl;
  final DateTime? blockedAt;

  String get displayName {
    final trimmed = name?.trim() ?? '';
    return trimmed.isEmpty ? AppStrings.deletedPartnerName : trimmed;
  }

  String get title =>
      (age != null && age! > 0) ? '$displayName, $age' : displayName;

  String? get avatarFullUrl {
    final trimmed = avatarUrl?.trim() ?? '';
    return trimmed.isEmpty ? null : ApiConfig.resolveUrl(trimmed);
  }

  factory BlockedPartner.fromJson(Map<String, dynamic> json) {
    final rawName = json['name'];
    final name = rawName is String && rawName.trim().isNotEmpty
        ? rawName.trim()
        : null;
    final rawAge = json['age'];
    final age = rawAge is num
        ? rawAge.toInt()
        : (rawAge is String ? int.tryParse(rawAge) : null);
    final rawAvatar = json['avatarUrl'];
    final avatarUrl = rawAvatar is String && rawAvatar.trim().isNotEmpty
        ? rawAvatar.trim()
        : null;
    final rawDate = json['blockedAt'];
    final blockedAt = rawDate is String
        ? DateTime.tryParse(rawDate)?.toLocal()
        : null;
    return BlockedPartner(
      partnerId: '${json['partnerId'] ?? json['id'] ?? json['_id'] ?? ''}'
          .trim(),
      name: name,
      age: age,
      avatarUrl: avatarUrl,
      blockedAt: blockedAt,
    );
  }

  @override
  List<Object?> get props => [partnerId, name, age, avatarUrl, blockedAt];
}

/// Body of `GET /api/users/blocks?page=&limit=`.
class BlockedPartnersResponse extends Equatable {
  const BlockedPartnersResponse({
    this.page = 1,
    this.limit = 20,
    this.total = 0,
    this.hasMore = false,
    this.blocks = const [],
  });

  final int page;
  final int limit;
  final int total;
  final bool hasMore;
  final List<BlockedPartner> blocks;

  factory BlockedPartnersResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    int toInt(Object? v, int fallback) =>
        v is num ? v.toInt() : (int.tryParse('$v') ?? fallback);
    final rawBlocks = json['blocks'];
    final blocks = <BlockedPartner>[
      if (rawBlocks is List)
        for (final item in rawBlocks)
          if (item is Map)
            BlockedPartner.fromJson(Map<String, dynamic>.from(item)),
    ];
    final page = toInt(json['page'], 1);
    final limit = toInt(json['limit'], 20);
    final total = toInt(json['total'], blocks.length);
    final hasMore = json['hasMore'] is bool
        ? json['hasMore'] as bool
        : (limit > 0 && page * limit < total);
    return BlockedPartnersResponse(
      page: page,
      limit: limit,
      total: total,
      hasMore: hasMore,
      blocks: [
        for (final b in blocks)
          if (b.partnerId.isNotEmpty) b,
      ],
    );
  }

  @override
  List<Object?> get props => [page, limit, total, hasMore, blocks];
}
