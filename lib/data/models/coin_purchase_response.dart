import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';

/// What was bought, as echoed by the server (`purchased`). Every field is
/// optional so a slimmer response still parses.
class PurchasedPackageModel extends Equatable {
  const PurchasedPackageModel({
    this.id = '',
    this.label = '',
    this.coins = 0,
    this.priceInr = 0,
  });

  final String id;
  final String label;
  final int coins;
  final num priceInr;

  factory PurchasedPackageModel.fromJson(Map<String, dynamic> json) {
    return PurchasedPackageModel(
      id: (json['id'] ?? json['packageId'])?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      coins: _toNum(json['coins'])?.toInt() ?? 0,
      priceInr: _toNum(json['priceInr']) ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'coins': coins,
    'priceInr': priceInr,
  };

  static num? _toNum(Object? v) =>
      v is num ? v : (v is String ? num.tryParse(v) : null);

  @override
  List<Object?> get props => [id, label, coins, priceInr];
}

/// Response of `POST /api/coins/purchase`:
/// `{ "coinBalance": 340, "purchased": { ... } }`.
class CoinPurchaseResponse extends Equatable {
  const CoinPurchaseResponse({required this.coinBalance, this.purchased});

  final int coinBalance;
  final PurchasedPackageModel? purchased;

  factory CoinPurchaseResponse.fromJson(Object? json) {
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
    final p = json['purchased'];
    return CoinPurchaseResponse(
      coinBalance: balance,
      purchased: p is Map
          ? PurchasedPackageModel.fromJson(Map<String, dynamic>.from(p))
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'coinBalance': coinBalance,
    'purchased': purchased?.toJson(),
  };

  @override
  List<Object?> get props => [coinBalance, purchased];
}
