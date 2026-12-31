import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../../data/models/razorpay_order_response.dart';
import 'google_play_payments.dart';

/// Result of one checkout attempt.
sealed class CheckoutResult {
  const CheckoutResult();
}

class CheckoutSuccess extends CheckoutResult {
  const CheckoutSuccess({
    required this.orderId,
    required this.paymentId,
    required this.signature,
  });

  final String orderId;
  final String paymentId;
  final String signature;
}

class CheckoutCancelled extends CheckoutResult {
  const CheckoutCancelled();
}

class CheckoutFailed extends CheckoutResult {
  const CheckoutFailed(this.message);

  final String message;
}

/// Opens a payment sheet for a server-created order and waits for the
/// outcome. Abstract so the bloc can be tested without the plugin.
abstract class PaymentCheckout {
  Future<CheckoutResult> open(
    RazorpayOrderResponse order, {
    required String description,
  });
}

/// Razorpay Checkout. The plugin is only created when a payment starts.
class RazorpayPaymentCheckout implements PaymentCheckout {
  static const String _appName = 'Crush Call';

  static int _activeCheckouts = 0;

  /// True while a native Razorpay checkout activity or Google's payment
  /// screen is covering the app, so mid-call diamond recharges do not trigger
  /// background auto-end.
  static bool get isCheckoutOpen =>
      _activeCheckouts > 0 || GooglePlayPayments.isOpen;

  @override
  Future<CheckoutResult> open(
    RazorpayOrderResponse order, {
    required String description,
  }) {
    final completer = Completer<CheckoutResult>();
    final razorpay = Razorpay();
    _activeCheckouts++;

    void finish(CheckoutResult result) {
      if (completer.isCompleted) return;
      if (_activeCheckouts > 0) _activeCheckouts--;
      completer.complete(result);
      razorpay.clear();
    }

    razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) {
      final orderId = r.orderId;
      final paymentId = r.paymentId;
      final signature = r.signature;
      if (orderId == null || paymentId == null || signature == null) {
        finish(const CheckoutFailed('Payment could not be confirmed.'));
        return;
      }
      finish(
        CheckoutSuccess(
          orderId: orderId,
          paymentId: paymentId,
          signature: signature,
        ),
      );
    });
    razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
      if (r.code == Razorpay.PAYMENT_CANCELLED) {
        finish(const CheckoutCancelled());
      } else {
        finish(const CheckoutFailed('Payment failed. Please try again.'));
      }
    });
    razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse _) {
      // An external wallet takes over; the outcome still comes back through
      // the success / error events, so nothing to do here.
    });

    try {
      razorpay.open({
        'key': order.keyId,
        'order_id': order.orderId,
        'amount': order.amount,
        'currency': order.currency,
        'name': _appName,
        'description': description,
        'prefill': {
          if (order.email != null) 'email': order.email,
          if (order.name != null) 'name': order.name,
        },
      });
    } catch (_) {
      finish(const CheckoutFailed('Could not open the payment screen.'));
    }
    return completer.future;
  }
}
