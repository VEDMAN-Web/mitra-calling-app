import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'coin_package_model.dart';

/// Response of `GET /api/coins/packages`: `{ "packages": [ ... ] }`.
class CoinPackagesResponse extends Equatable {
  const CoinPackagesResponse({this.packages = const []});

  final List<CoinPackageModel> packages;

  factory CoinPackagesResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final raw = json['packages'];
    return CoinPackagesResponse(
      packages: raw is List
          ? [
              for (final p in raw)
                if (p is Map) CoinPackageModel.fromJson(Map.from(p)),
            ]
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'packages': [for (final p in packages) p.toJson()],
  };

  @override
  List<Object?> get props => [packages];
}
