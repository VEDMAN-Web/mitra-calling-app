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
    this.favorites = const [],
    this.createdAt,
    this.version,
    this.age,
    this.avatarUrl,
    this.imageUrl,
    this.isVipUnlock = false,
  });

  final String id;
  final String name;
  final bool isGuest;
  final int coinBalance;

  /// The user's diamond balance from `GET /api/users/me`.
  final int diamondBalance;
  final List<String> favorites;
  final DateTime? createdAt;

  /// Server-side `__v` document version.
  final int? version;

  /// Set once the user edits their profile.
  final int? age;
  final String? avatarUrl;

  /// Uploaded profile picture (from the `image` upload).
  final String? imageUrl;

  /// `isVipUnlock` of `GET /api/users/me`: the user may open VIP partners.
  /// False (locked) when the server does not say.
  final bool isVipUnlock;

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
    final createdAt = json['createdAt'];
    return GuestUserModel(
      id: (json['_id'] ?? json['id'])?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      isGuest: json['isGuest'] is bool ? json['isGuest'] as bool : true,
      coinBalance: _toInt(json['coinBalance']) ?? 0,
      diamondBalance: _toInt(json['diamondBalance']) ?? 0,
      favorites: rawFavorites is List
          ? [
              for (final f in rawFavorites)
                if (f != null) f is Map ? (f['_id'] ?? '').toString() : '$f',
            ]
          : const [],
      createdAt: createdAt is String ? DateTime.tryParse(createdAt) : null,
      version: _toInt(json['__v']),
      age: _toInt(json['age']),
      avatarUrl: _str(json['avatarUrl']),
      imageUrl: _str(json['imageUrl']),
      isVipUnlock: json['isVipUnlock'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    '_id': id,
    'name': name,
    'isGuest': isGuest,
    'coinBalance': coinBalance,
    'diamondBalance': diamondBalance,
    'favorites': favorites,
    'createdAt': createdAt?.toUtc().toIso8601String(),
    '__v': version,
    'age': age,
    'avatarUrl': avatarUrl,
    'imageUrl': imageUrl,
    'isVipUnlock': isVipUnlock,
  };

  static String? _str(Object? v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  static int? _toInt(Object? v) =>
      v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

  @override
  List<Object?> get props => [
    id,
    name,
    isGuest,
    coinBalance,
    diamondBalance,
    favorites,
    createdAt,
    version,
    age,
    avatarUrl,
    imageUrl,
    isVipUnlock,
  ];

  /// This user with [isVipUnlock] replaced.
  GuestUserModel withVipUnlock(bool value) => GuestUserModel(
    id: id,
    name: name,
    isGuest: isGuest,
    coinBalance: coinBalance,
    diamondBalance: diamondBalance,
    favorites: favorites,
    createdAt: createdAt,
    version: version,
    age: age,
    avatarUrl: avatarUrl,
    imageUrl: imageUrl,
    isVipUnlock: value,
  );
}
