import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';

/// One entry of `GET /partners/blocks`.
class BlockedUser extends Equatable {
  const BlockedUser({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.blockedAt,
  });

  factory BlockedUser.fromJson(Map<String, dynamic> json) => BlockedUser(
    id: Json.id(json['id'] ?? json['_id']),
    // The API sends null when the user account no longer exists.
    name: Json.string(json['name']) ?? 'Deleted user',
    avatarUrl: Json.string(json['avatarUrl']),
    blockedAt: Json.date(json['blockedAt']),
  );

  final String id;
  final String name;
  final String? avatarUrl;
  final DateTime? blockedAt;

  @override
  List<Object?> get props => [id, name, avatarUrl, blockedAt];
}

/// Why a user is being reported (`reason` in `POST /partners/reports`).
enum ReportReason {
  underage('underage', 'Underage'),
  sexualHarassment('sexual_harassment', 'Sexual harassment'),
  abusive('abusive', 'Abusive behaviour'),
  spam('spam', 'Spam'),
  fakeProfile('fake_profile', 'Fake profile'),
  other('other', 'Something else');

  const ReportReason(this.apiValue, this.label);

  final String apiValue;
  final String label;
}
