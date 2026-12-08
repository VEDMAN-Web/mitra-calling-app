import 'package:equatable/equatable.dart';

import '../../core/network/api_exception.dart';

/// Response of `POST /api/diamonds/razorpay/order`: everything Razorpay
/// Checkout needs to open for one diamond pack.
class RazorpayOrderResponse extends Equatable {
  const RazorpayOrderResponse({
    required this.keyId,
    required this.orderId,
    required this.amount,
    this.currency = 'INR',
    this.diamonds = 0,
    this.email,
    this.name,
  });

  final String keyId;
  final String orderId;

  /// In paise.
  final int amount;
  final String currency;
  final int diamonds;
  final String? email;
  final String? name;

  factory RazorpayOrderResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(
        'Unexpected server response.',
        type: ApiErrorType.parsing,
      );
    }
    final keyId = json['keyId'];
    final orderId = json['orderId'];
    final amount = json['amount'];
    if (keyId is! String || orderId is! String || amount is! num) {
      throw const ApiException(
        'Unexpected server response.',
        type: ApiErrorType.parsing,
      );
    }
    final prefill = json['prefill'];
    String? read(String key) {
      final v = prefill is Map ? prefill[key] : null;
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    final diamonds = json['diamonds'];
    final currency = json['currency'];
    return RazorpayOrderResponse(
      keyId: keyId,
      orderId: orderId,
      amount: amount.toInt(),
      currency: currency is String ? currency : 'INR',
      diamonds: diamonds is num ? diamonds.toInt() : 0,
      email: read('email'),
      name: read('name'),
    );
  }

  @override
  List<Object?> get props => [
    keyId,
    orderId,
    amount,
    currency,
    diamonds,
    email,
    name,
  ];
}
