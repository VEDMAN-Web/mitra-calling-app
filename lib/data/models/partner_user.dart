import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';

/// One row from `GET /partners/users` — a user the partner can call.
class PartnerUser extends Equatable {
  const PartnerUser({required this.id, required this.name, this.avatarUrl});

  factory PartnerUser.fromJson(Map<String, dynamic> json) {
    final avatar = Json.string(
      Json.pick(json, const [
        'avatarUrl',
        'photoUrl',
        'avatar',
        'profileImage',
        'photo',
      ]),
    )?.trim();
    return PartnerUser(
      id: Json.id(json['_id'] ?? json['id']),
      name: Json.string(json['name']) ?? 'User',
      avatarUrl: avatar == null || avatar.isEmpty ? null : avatar,
    );
  }

  final String id;
  final String name;
  final String? avatarUrl;

  @override
  List<Object?> get props => [id, name, avatarUrl];
}
