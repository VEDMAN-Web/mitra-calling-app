import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_config.dart';
import '../../core/network/api_exception.dart';
import 'profile_model.dart';

/// One reel from `GET /api/discover/reels`. Missing / null fields fall back
/// to empty values.
class ReelModel extends Equatable {
  const ReelModel({
    required this.partnerId,
    required this.name,
    this.age = 0,
    this.avatarUrl = '',
    required this.reelUrl,
    this.reelIndex = 0,
    this.isFavorited = false,
  });

  final String partnerId;
  final String name;
  final int age;

  /// Usually a server-relative path such as `/uploads/partners/x.jpg`.
  final String avatarUrl;
  final String reelUrl;
  final int reelIndex;
  final bool isFavorited;

  /// A partner can have several reels: this is unique per reel.
  String get key => '$partnerId#$reelIndex';

  /// [avatarUrl] resolved against the API base URL (null when empty).
  String? get avatarFullUrl =>
      avatarUrl.trim().isEmpty ? null : ApiConfig.resolveUrl(avatarUrl);

  /// The video URL, relative paths resolved against the API base URL.
  String get videoUrl => ApiConfig.resolveUrl(reelUrl);

  ReelModel copyWith({bool? isFavorited}) => ReelModel(
    partnerId: partnerId,
    name: name,
    age: age,
    avatarUrl: avatarUrl,
    reelUrl: reelUrl,
    reelIndex: reelIndex,
    isFavorited: isFavorited ?? this.isFavorited,
  );

  factory ReelModel.fromJson(Map<String, dynamic> json) {
    String s(Object? v) => v is String ? v : '';
    return ReelModel(
      partnerId: s(json['partnerId'] ?? json['id']),
      name: s(json['name']),
      age: ProfileModel.parseInt(json['age']) ?? 0,
      avatarUrl: s(json['avatarUrl']),
      reelUrl: s(json['reelUrl']),
      reelIndex: ProfileModel.parseInt(json['reelIndex']) ?? 0,
      isFavorited: json['isFavorited'] == true,
    );
  }

  @override
  List<Object?> get props => [
    partnerId,
    name,
    age,
    avatarUrl,
    reelUrl,
    reelIndex,
    isFavorited,
  ];
}

/// Body of `GET /api/discover/reels?limit=`.
class ReelsResponse extends Equatable {
  const ReelsResponse({required this.reels, this.limit = 0, bool? hasMore})
    : _hasMore = hasMore;

  final List<ReelModel> reels;
  final int limit;
  final bool? _hasMore;

  /// The server's `hasMore`; if it is missing, a full batch means there may
  /// be more.
  bool get hasMore => _hasMore ?? (limit > 0 && reels.length >= limit);

  factory ReelsResponse.fromJson(Object? json, {int limit = 0}) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final reels = json['reels'];
    return ReelsResponse(
      limit: limit,
      hasMore: json['hasMore'] is bool
          ? json['hasMore'] as bool
          : reels is List && limit > 0 && reels.length >= limit,
      reels: reels is List
          ? [
                  for (final item in reels)
                    if (item is Map)
                      ReelModel.fromJson(Map<String, dynamic>.from(item)),
                ]
                .where(
                  (r) =>
                      r.partnerId.isNotEmpty &&
                      r.reelUrl.isNotEmpty &&
                      // Blank grey test files on the server.
                      !r.reelUrl.contains('/dummy-reel-'),
                )
                .toList()
          : const [],
    );
  }

  @override
  List<Object?> get props => [reels, limit, hasMore];
}
