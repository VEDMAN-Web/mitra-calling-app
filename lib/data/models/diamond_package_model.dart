import 'package:equatable/equatable.dart';

/// One purchasable diamond pack from `GET /api/diamonds/packages`.
///
/// Field names are read leniently (e.g. `_id` or `id`, `price` or
/// `priceInr`) so small backend naming differences still parse.
class DiamondPackageModel extends Equatable {
  const DiamondPackageModel({
    this.id = '',
    this.productId = '',
    this.diamonds = 0,
    this.label = '',
    this.price = 0,
    this.originalPrice,
    this.discountPercent,
    this.bestValue = false,
  });

  final String id;

  /// The pack's product id in Google Play, e.g. "starter".
  final String productId;
  final int diamonds;
  final String label;

  /// What the user pays.
  final num price;

  /// Price before the discount (shown struck through). Null when the API
  /// sends none or it is not higher than [price].
  final num? originalPrice;

  /// "60" for "60% Off". Taken from the API, or worked out from
  /// [originalPrice] and [price] when the API only sends prices.
  final int? discountPercent;

  /// Optional in the API; missing means `false`.
  final bool bestValue;

  /// "₹199": what the user pays with Razorpay.
  String get priceLabel => formatPrice(price);

  /// "₹250" or null when there is no original price to show.
  String? get originalPriceLabel =>
      originalPrice == null ? null : formatPrice(originalPrice!);

  factory DiamondPackageModel.fromJson(Map<String, dynamic> json) {
    final price =
        _firstNum(json, const [
          'price',
          'priceInr',
          'finalPrice',
          'discountedPrice',
          'salePrice',
          'amount',
        ]) ??
        0;
    var original = _firstNum(json, const [
      'originalPrice',
      'originalPriceInr',
      'mrp',
      'actualPrice',
      'oldPrice',
      'strikePrice',
      'basePrice',
    ]);
    if (original != null && original <= price) original = null;

    var discount = _firstNum(json, const [
      'discountPercent',
      'discountPercentage',
      'discount',
      'offPercent',
      'off',
    ])?.round();
    if ((discount == null || discount <= 0) && original != null) {
      discount = ((original - price) / original * 100).round();
    }
    if (discount != null && discount <= 0) discount = null;

    return DiamondPackageModel(
      id: (json['_id'] ?? json['id'] ?? json['packageId'])?.toString() ?? '',
      productId: json['id']?.toString() ?? '',
      diamonds:
          _firstNum(json, const [
            'diamonds',
            'diamondCount',
            'diamondAmount',
            'quantity',
            'coins',
          ])?.toInt() ??
          0,
      label: (json['label'] ?? json['name'] ?? json['title'])?.toString() ?? '',
      price: price,
      originalPrice: original,
      discountPercent: discount,
      bestValue: [
        json['bestValue'],
        json['isBestValue'],
        json['popular'],
        json['isPopular'],
      ].any((v) => v == true),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'diamonds': diamonds,
    'label': label,
    'price': price,
    'originalPrice': originalPrice,
    'discountPercent': discountPercent,
    'bestValue': bestValue,
  };

  static num? _firstNum(Map<String, dynamic> json, List<String> keys) {
    for (final k in keys) {
      final v = json[k];
      final n = v is num ? v : (v is String ? num.tryParse(v) : null);
      if (n != null) return n;
    }
    return null;
  }

  /// "₹1,250": whole rupees (rounded) with thousands separators.
  static String formatPrice(num value) =>
      '₹${groupThousands('${value.round()}')}';

  /// "8820" -> "8,820".
  static String groupThousands(String digits) {
    final negative = digits.startsWith('-');
    final s = negative ? digits.substring(1) : digits;
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return '${negative ? '-' : ''}$buf';
  }

  @override
  List<Object?> get props => [
    id,
    productId,
    diamonds,
    label,
    price,
    originalPrice,
    discountPercent,
    bestValue,
  ];
}
