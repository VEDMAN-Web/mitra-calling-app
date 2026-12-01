import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';
import 'partner_profile.dart';

/// Result of a successful OTP verification.
class AuthSession extends Equatable {
  const AuthSession({
    required this.token,
    required this.partner,
    this.isNewPartner = false,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
    token: Json.string(json['token']) ?? '',
    partner: PartnerProfile.fromJson(Json.map(json['partner'])),
    isNewPartner: Json.boolean(json['isNewPartner']),
  );

  final String token;
  final PartnerProfile partner;
  final bool isNewPartner;

  @override
  List<Object?> get props => [token, partner, isNewPartner];
}
