import 'package:mitra_user_app/core/payments/payment_checkout.dart';
import 'package:mitra_user_app/data/models/razorpay_order_response.dart';

/// Stands in for Razorpay Checkout: records each order and answers with
/// [result] (a successful payment unless a test changes it).
class FakeCheckout implements PaymentCheckout {
  CheckoutResult? result;
  final List<RazorpayOrderResponse> opened = [];

  @override
  Future<CheckoutResult> open(
    RazorpayOrderResponse order, {
    required String description,
  }) async {
    opened.add(order);
    return result ??
        CheckoutSuccess(
          orderId: order.orderId,
          paymentId: 'pay_test',
          signature: 'sig_test',
        );
  }
}
