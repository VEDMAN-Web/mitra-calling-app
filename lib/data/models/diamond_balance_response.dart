import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';

/// Response of `GET /api/diamonds/balance`: `{ "diamondBalance": 120 }`.
class DiamondBalanceResponse extends Equatable {
  const DiamondBalanceResponse({this.diamondBalance = 0});

  final int diamondBalance;

  factory DiamondBalanceResponse.fromJson(Object? json) {
    final balance = readDiamondBalance(json);
    if (balance == null) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    return DiamondBalanceResponse(diamondBalance: balance);
  }

  Map<String, dynamic> toJson() => {'diamondBalance': diamondBalance};

  @override
  List<Object?> get props => [diamondBalance];
}

/// Finds the diamond balance in a response body (top level, or inside
/// `data` / `user` / `wallet`). Null when there is none.
int? readDiamondBalance(Object? json) {
  if (json is! Map) return null;
  for (final key in const [
    'diamondBalance',
    'diamonds',
    'balance',
    'diamond_balance',
  ]) {
    final v = json[key];
    final n = v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
    if (n != null) return n;
  }
  for (final key in const ['data', 'user', 'wallet']) {
    final nested = readDiamondBalance(json[key]);
    if (nested != null) return nested;
  }
  return null;
}
