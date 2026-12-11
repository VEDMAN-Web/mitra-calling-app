import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/widgets/diamond_price_text.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/data/repositories/diamond_repository.dart';
import 'package:mitra_user_app/core/payments/payment_checkout.dart';
import 'package:mitra_user_app/features/video_call/view/call_limit_dialog.dart';

import 'support/fake_checkout.dart';

/// The real response shape, plus one pack with a discount so the "% Off"
/// badge and struck-through price can be checked.
const _packages = '''
{"packages": [
  {"id": "starter", "diamonds": 100, "label": "Starter", "priceInr": 49},
  {"id": "popular", "diamonds": 250, "label": "Popular", "priceInr": 99},
  {"id": "extra_value", "diamonds": 600, "label": "Extra Value", "priceInr": 199, "bestValue": true},
  {"id": "deal", "diamonds": 8820, "label": "Deal", "priceInr": 100, "originalPrice": 250, "discountPercent": 60}
]}
''';

class _Api extends Fake implements ApiService {
  _Api({this.body = _packages, this.fail = false});

  String body;
  bool fail;
  final List<String> paths = [];
  final List<Object?> purchases = [];
  Completer<void>? gate;

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    paths.add(path);
    if (gate != null) await gate!.future;
    if (fail) throw const ApiException('Could not load packs.');
    return ApiResponse(statusCode: 200, data: jsonDecode(body));
  }

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    paths.add(path);
    if (path == '/api/diamonds/razorpay/order') {
      purchases.add(data);
      return ApiResponse(
        statusCode: 201,
        data: {
          'keyId': 'rzp_test_key',
          'orderId': 'order_1',
          'amount': 10000,
          'currency': 'INR',
        },
      );
    }
    return ApiResponse(
      statusCode: 200,
      data: jsonDecode(
        '{"diamondBalance": 700, "message": "Purchase successful"}',
      ),
    );
  }
}

void main() {
  Future<void> open(WidgetTester tester, _Api api, {bool settle = true}) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = const Size(1080, 2340);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider(create: (_) => DiamondRepository(apiService: api)),
          RepositoryProvider<PaymentCheckout>(create: (_) => FakeCheckout()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDiamondPurchaseDialog(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('shows the API packs in the Buy Diamonds layout', (tester) async {
    final api = _Api();
    await open(tester, api);
    expect(api.paths, ['/api/diamonds/packages']);
    expect(find.byKey(const ValueKey('call-limit-dialog')), findsOneWidget);
    expect(find.text('Buy Diamonds'), findsOneWidget);
    expect(
      find.text(
        'Get diamonds to make video calls, chat and unlock premium features.',
      ),
      findsOneWidget,
    );
    // Real values from the response.
    expect(find.text('600'), findsOneWidget);
    expect(find.text('8,820'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DiamondPriceText),
        matching: find.text('49'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(DiamondPriceText),
        matching: find.text('99'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(DiamondPriceText),
        matching: find.text('199'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(DiamondPriceText),
        matching: find.text('100'),
      ),
      findsOneWidget,
    );
    expect(find.text('Diamonds'), findsNothing);
    // Discount pack: badge and struck-through old price.
    expect(find.text('60% Off'), findsOneWidget);
    final old = tester.widget<Text>(
      find.descendant(
        of: find.byType(DiamondPriceText),
        matching: find.text('250'),
      ),
    );
    expect(old.style?.decoration, TextDecoration.lineThrough);
    // Best-value pack without a discount gets the "Best value" badge.
    expect(find.text('Best value'), findsOneWidget);
    // The diamond artwork is the app's PNG, not an icon.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is ResizeImage &&
            ((w.image as ResizeImage).imageProvider as AssetImage).assetName ==
                'assets/images/diamond_icon.png',
      ),
      findsWidgets,
    );
    expect(find.byIcon(Icons.diamond_rounded), findsNothing);
    expect(find.text('Continue'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 3 cards per row.
    Rect r(String id) =>
        tester.getRect(find.byKey(ValueKey('call-limit-pack-$id')));
    expect(r('starter').top, r('popular').top);
    expect(r('popular').top, r('extra_value').top);
    expect(r('deal').top, greaterThan(r('starter').bottom));
  });

  testWidgets('Continue buys the selected pack by its packageId', (
    tester,
  ) async {
    final api = _Api();
    await open(tester, api);
    // Best value is preselected; pick another one.
    await tester.tap(find.byKey(const ValueKey('call-limit-pack-deal')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('call-limit-continue')));
    await tester.pumpAndSettle();
    expect(api.purchases, [
      {'packageId': 'deal'},
    ]);
    expect(api.paths.last, '/api/diamonds/razorpay/verify');
    // Success closes the dialog.
    expect(find.byKey(const ValueKey('call-limit-dialog')), findsNothing);
    await tester.pump(const Duration(seconds: 4)); // toast timer
  });

  testWidgets('loading shimmer, then error with Retry, then packs', (
    tester,
  ) async {
    final api = _Api(fail: true)..gate = Completer();
    await open(tester, api, settle: false);
    expect(find.byKey(const ValueKey('call-limit-shimmer')), findsOneWidget);
    api.gate!.complete();
    api.gate = null;
    await tester.pumpAndSettle();
    expect(find.text('Could not load packs.'), findsOneWidget);
    expect(api.purchases, isEmpty);

    api.fail = false;
    await tester.tap(find.byKey(const ValueKey('call-limit-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('call-limit-packs')), findsOneWidget);
  });

  testWidgets('empty list shows the empty state', (tester) async {
    await open(tester, _Api(body: '{"packages": []}'));
    expect(find.text('No diamond packs available'), findsOneWidget);
  });

  testWidgets('close button dismisses', (tester) async {
    await open(tester, _Api());
    await tester.tap(find.byKey(const ValueKey('call-limit-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('call-limit-dialog')), findsNothing);
  });
}
