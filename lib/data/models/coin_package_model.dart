import 'package:equatable/equatable.dart';

/// One purchasable coin pack from `GET /api/coins/packages`.
class CoinPackageModel extends Equatable {
  const CoinPackageModel({
    this.id = '',
    this.coins = 0,
    this.label = '',
    this.priceInr = 0,
    this.bestValue = false,
  });

  final String id;
  final int coins;
  final String label;
  final num priceInr;

  /// Optional in the API; missing means `false`.
  final bool bestValue;

  /// "₹199" (no decimals for whole prices).
  String get priceLabel =>
      '₹${priceInr == priceInr.roundToDouble() ? priceInr.toInt() : priceInr}';

  factory CoinPackageModel.fromJson(Map<String, dynamic> json) {
    return CoinPackageModel(
      id: json['id']?.toString() ?? '',
      coins: _toNum(json['coins'])?.toInt() ?? 0,
      label: json['label']?.toString() ?? '',
      priceInr: _toNum(json['priceInr']) ?? 0,
      bestValue: json['bestValue'] is bool ? json['bestValue'] as bool : false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'coins': coins,
    'label': label,
    'priceInr': priceInr,
    'bestValue': bestValue,
  };

  static num? _toNum(Object? v) =>
      v is num ? v : (v is String ? num.tryParse(v) : null);

  @override
  List<Object?> get props => [id, coins, label, priceInr, bestValue];
}
