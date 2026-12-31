import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'diamond_package_model.dart';

/// Response of `GET /api/diamonds/packages`: `{ "packages": [ ... ] }`.
/// A bare list, or the list under `data`, is accepted too.
class DiamondPackagesResponse extends Equatable {
  const DiamondPackagesResponse({
    this.packages = const [],
    this.googlePlayBilling = false,
  });

  final List<DiamondPackageModel> packages;

  /// The server wants purchases to start on Google's payment screen.
  final bool googlePlayBilling;

  factory DiamondPackagesResponse.fromJson(Object? json) {
    final raw = _findList(json);
    if (raw == null) {
      if (json is Map) return const DiamondPackagesResponse();
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    return DiamondPackagesResponse(
      packages: [
        for (final p in raw)
          if (p is Map) DiamondPackageModel.fromJson(Map.from(p)),
      ],
      googlePlayBilling: json is Map && json['googlePlayBilling'] == true,
    );
  }

  static List? _findList(Object? json) {
    if (json is List) return json;
    if (json is! Map) return null;
    for (final key in const ['packages', 'diamondPackages', 'data']) {
      final v = json[key];
      if (v is List) return v;
      if (v is Map) {
        final nested = _findList(v);
        if (nested != null) return nested;
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'packages': [for (final p in packages) p.toJson()],
    'googlePlayBilling': googlePlayBilling,
  };

  @override
  List<Object?> get props => [packages, googlePlayBilling];
}
