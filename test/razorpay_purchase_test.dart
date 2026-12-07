import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/payments/payment_checkout.dart';
import 'package:mitra_user_app/data/repositories/diamond_repository.dart';
import 'package:mitra_user_app/features/wallet/bloc/diamond_bloc.dart';

import 'support/fake_checkout.dart';

class _Api extends Fake implements ApiService {
  final List<String> posts = [];
  final List<Object?> bodies = [];

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    return ApiResponse(
      statusCode: 200,
      data: {
        'packages': [
          {'_id': 'pk1', 'diamonds': 250, 'priceInr': 99},
        ],
      },
    );
  }

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    posts.add(path);
    bodies.add(data);
    if (path == '/api/diamonds/razorpay/order') {
      return ApiResponse(
        statusCode: 201,
        data: {
          'keyId': 'rzp_test_key',
          'orderId': 'order_1',
          'amount': 9900,
          'currency': 'INR',
          'diamonds': 250,
        },
      );
    }
    return ApiResponse(
      statusCode: 200,
      data: {'diamondBalance': 350, 'diamondsAdded': 250},
    );
  }
}

void main() {
  Future<(DiamondBloc, _Api, FakeCheckout)> ready() async {
    final api = _Api();
    final checkout = FakeCheckout();
    final bloc = DiamondBloc(
      repository: DiamondRepository(apiService: api),
      checkout: checkout,
    );
    bloc.add(const DiamondPackagesRequested());
    await bloc.stream.firstWhere(
      (s) => s.packsStatus == DiamondPacksStatus.success,
    );
    return (bloc, api, checkout);
  }

  test(
    'a paid checkout is verified with the server and adds diamonds',
    () async {
      final (bloc, api, checkout) = await ready();
      bloc.add(const DiamondPurchaseRequested());
      final done = await bloc.stream.firstWhere((s) => s.notice != null);

      expect(checkout.opened.single.orderId, 'order_1');
      expect(checkout.opened.single.amount, 9900);
      expect(api.posts, [
        '/api/diamonds/razorpay/order',
        '/api/diamonds/razorpay/verify',
      ]);
      expect(api.bodies.last, {
        'razorpayOrderId': 'order_1',
        'razorpayPaymentId': 'pay_test',
        'razorpaySignature': 'sig_test',
      });
      expect(done.balance, 350);
      expect(done.notice!.isError, isFalse);
      expect(done.isPurchasing, isFalse);
      await bloc.close();
    },
  );

  test('a cancelled checkout is never sent for verification', () async {
    final (bloc, api, checkout) = await ready();
    checkout.result = const CheckoutCancelled();
    bloc.add(const DiamondPurchaseRequested());
    final done = await bloc.stream.firstWhere((s) => s.notice != null);

    expect(api.posts, ['/api/diamonds/razorpay/order']);
    expect(done.notice!.message, 'Payment cancelled');
    expect(done.notice!.isError, isTrue);
    expect(done.isPurchasing, isFalse);
    await bloc.close();
  });

  test('a failed checkout shows its message and adds nothing', () async {
    final (bloc, api, checkout) = await ready();
    checkout.result = const CheckoutFailed('Payment failed. Please try again.');
    bloc.add(const DiamondPurchaseRequested());
    final done = await bloc.stream.firstWhere((s) => s.notice != null);

    expect(api.posts, ['/api/diamonds/razorpay/order']);
    expect(done.notice!.message, 'Payment failed. Please try again.');
    expect(done.balance, 0);
    await bloc.close();
  });
}
