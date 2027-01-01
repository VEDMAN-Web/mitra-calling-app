import 'package:equatable/equatable.dart';

import '../../core/network/api_config.dart';

/// The `user` object of the guest-login response.
class GuestUserModel extends Equatable {
  const GuestUserModel({
    this.id = '',
    this.name = '',
    this.isGuest = true,
    this.coinBalance = 0,
    this.diamondBalance = 0,
    this.freeCallAvailable = false,
    this.hasServerFreeCallFlag = false,
    this.favorites = const [],
    this.blockedPartnerIds = const [],
    this.createdAt,
    this.version,
    this.age,
    this.avatarUrl,
    this.imageUrl,
  });

  final String id;
  final String name;
  final bool isGuest;
  final int coinBalance;

  /// The user's diamond balance from `GET /api/users/me`.
  final int diamondBalance;

  /// Whether this newly registered user still has their one-time 30s free
  /// first call available (`freeCallAvailable` from auth / `/users/me`).
  final bool freeCallAvailable;

  /// True when the server payload explicitly carried `freeCallAvailable`.
  final bool hasServerFreeCallFlag;
  final List<String> favorites;

  /// Partner IDs blocked by **this user** (from `GET /api/users/me`).
  final List<String> blockedPartnerIds;
  final DateTime? createdAt;

  /// Server-side `__v` document version.
  final int? version;

  /// Set once the user edits their profile.
  final int? age;
  final String? avatarUrl;

  /// Uploaded profile picture (from the `image` upload).
  final String? imageUrl;

  /// The picture to show: the uploaded one first, then the avatar URL, as a
  /// full URL. Null when the user has neither.
  String? get displayImageUrl {
    for (final u in [imageUrl, avatarUrl]) {
      if (u != null && u.trim().isNotEmpty) return ApiConfig.resolveUrl(u);
    }
    return null;
  }

  factory GuestUserModel.fromJson(Map<String, dynamic> json) {
    final rawFavorites = json['favorites'];
    final rawBlocked = json['blockedPartnerIds'];
    final createdAt = json['createdAt'];
    final rawFreeCall = json['freeCallAvailable'];
    return GuestUserModel(
      id: (json['_id'] ?? json['id'])?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      isGuest: json['isGuest'] is bool ? json['isGuest'] as bool : true,
      coinBalance: _toInt(json['coinBalance']) ?? 0,
      diamondBalance: _toInt(json['diamondBalance']) ?? 0,
      freeCallAvailable: rawFreeCall == true,
      hasServerFreeCallFlag: rawFreeCall is bool,
      favorites: rawFavorites is List
          ? [
              for (final f in rawFavorites)
                if (f != null) f is Map ? (f['_id'] ?? '').toString() : '$f',
            ]
          : const [],
      blockedPartnerIds: rawBlocked is List
          ? [
              for (final id in rawBlocked)
                if (id != null && '$id'.trim().isNotEmpty)
                  id is Map ? '${id['_id'] ?? id['id'] ?? ''}'.trim() : '$id'.trim(),
            ].where((id) => id.isNotEmpty).toList()
          : const [],
      createdAt: createdAt is String ? DateTime.tryParse(createdAt) : null,
      version: _toInt(json['__v']),
      age: _toInt(json['age']),
      avatarUrl: _str(json['avatarUrl']),
      imageUrl: _str(json['imageUrl']),
    );
  }

  Map<String, dynamic> toJson() => {
    '_id': id,
    'name': name,
    'isGuest': isGuest,
    'coinBalance': coinBalance,
    'diamondBalance': diamondBalance,
    if (hasServerFreeCallFlag || freeCallAvailable)
      'freeCallAvailable': freeCallAvailable,
    'favorites': favorites,
    'blockedPartnerIds': blockedPartnerIds,
    'createdAt': createdAt?.toUtc().toIso8601String(),
    '__v': version,
    'age': age,
    'avatarUrl': avatarUrl,
    'imageUrl': imageUrl,
  };

  static String? _str(Object? v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  static int? _toInt(Object? v) =>
      v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

  GuestUserModel copyWith({
    int? diamondBalance,
    bool? freeCallAvailable,
    List<String>? blockedPartnerIds,
  }) => GuestUserModel(
    id: id,
    name: name,
    isGuest: isGuest,
    coinBalance: coinBalance,
    diamondBalance: diamondBalance ?? this.diamondBalance,
    freeCallAvailable: freeCallAvailable ?? this.freeCallAvailable,
    hasServerFreeCallFlag: hasServerFreeCallFlag || freeCallAvailable != null,
    favorites: favorites,
    blockedPartnerIds: blockedPartnerIds ?? this.blockedPartnerIds,
    createdAt: createdAt,
    version: version,
    age: age,
    avatarUrl: avatarUrl,
    imageUrl: imageUrl,
  );

  @override
  List<Object?> get props => [
    id,
    name,
    isGuest,
    coinBalance,
    diamondBalance,
    freeCallAvailable,
    favorites,
    blockedPartnerIds,
    createdAt,
    version,
    age,
    avatarUrl,
    imageUrl,
  ];
}
