import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';

/// Response of `GET /api/coins/balance`: `{ "coinBalance": 100 }`.
class CoinBalanceResponse extends Equatable {
  const CoinBalanceResponse({this.coinBalance = 0});

  final int coinBalance;

  factory CoinBalanceResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final v = json['coinBalance'];
    final balance = v is num
        ? v.toInt()
        : (v is String ? int.tryParse(v) : null);
    if (balance == null) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    return CoinBalanceResponse(coinBalance: balance);
  }

  Map<String, dynamic> toJson() => {'coinBalance': coinBalance};

  @override
  List<Object?> get props => [coinBalance];
}
