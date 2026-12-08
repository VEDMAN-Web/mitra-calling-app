import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'profile_model.dart';

/// Body of `GET /api/discover/{partnerId}`: `{ "profile": { ... } }`.
///
/// Every profile field is parsed null-safely by [ProfileModel.fromJson]
/// (missing values fall back to empty strings / lists, `0` and `false`).
class PartnerDetailsResponse extends Equatable {
  const PartnerDetailsResponse({required this.profile});

  final ProfileModel profile;

  factory PartnerDetailsResponse.fromJson(Object? json) {
    final profile = json is Map ? json['profile'] : null;
    if (profile is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final parsed = ProfileModel.fromJson(Map<String, dynamic>.from(profile));
    if (parsed.id.isEmpty) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    return PartnerDetailsResponse(profile: parsed);
  }

  @override
  List<Object?> get props => [profile];
}
