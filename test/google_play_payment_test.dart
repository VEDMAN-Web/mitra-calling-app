import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
// ignore: depend_on_referenced_packages
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/payments/google_play_payments.dart';
import 'package:mitra_user_app/core/payments/payment_checkout.dart';
import 'package:mitra_user_app/data/models/diamond_purchase_response.dart';
import 'package:mitra_user_app/data/repositories/diamond_repository.dart';
import 'package:mitra_user_app/features/wallet/bloc/diamond_bloc.dart';

import 'support/fake_checkout.dart';

class _Api extends Fake implements ApiService {
  _Api({required this.googlePlay});

  final bool googlePlay;
  final List<String> posts = [];
  final List<Object?> bodies = [];

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async => ApiResponse(
    statusCode: 200,
    data: {
      'packages': [
        {'_id': 'pk1', 'id': 'popular', 'diamonds': 250, 'priceInr': 99},
      ],
      'googlePlayBilling': googlePlay,
    },
  );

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

class _FakePlay implements PlayPayments {
  PlayResult result = const PlayCancelled();
  final List<String> bought = [];
  int finished = 0;

  @override
  Future<PlayResult> buy(String productId) async {
    bought.add(productId);
    return result;
  }

  @override
  Future<void> finishOldPurchases() async => finished++;
}

/// The Play Store as the purchase plugin sees it.
class _FakeStore extends Fake implements BillingClient {
  _FakeStore(this.onPurchases, this.onChoice);

  final PurchasesUpdatedListener onPurchases;
  final UserSelectedAlternativeBillingListener? onChoice;

  bool installed = true;
  bool _ready = false;
  bool _open = false;
  BillingChoiceMode? mode;
  Set<String> products = {'popular'};
  List<PurchaseWrapper> owned = [];
  BillingResponse launchAnswer = BillingResponse.ok;
  final List<(String, String?)> launched = [];
  final List<String> consumed = [];

  static const _ok = BillingResultWrapper(responseCode: BillingResponse.ok);

  @override
  Future<BillingResultWrapper> startConnection({
    required OnBillingServiceDisconnected onBillingServiceDisconnected,
    BillingChoiceMode billingChoiceMode = BillingChoiceMode.playBillingOnly,
    Object? pendingPurchasesParams,
  }) async {
    // Like the native side: the mode is fixed until the connection is ended.
    if (!_open) mode = billingChoiceMode;
    _open = true;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    _ready = installed;
    return installed
        ? _ok
        : const BillingResultWrapper(
            responseCode: BillingResponse.billingUnavailable,
          );
  }

  @override
  Future<void> endConnection() async => _open = _ready = false;

  @override
  Future<bool> isReady() async => _ready;

  @override
  Future<ProductDetailsResponseWrapper> queryProductDetails({
    required List<ProductWrapper> productList,
  }) async => ProductDetailsResponseWrapper(
    billingResult: _ok,
    productDetailsList: [
      for (final p in productList)
        if (p.productType == ProductType.inapp &&
            products.contains(p.productId))
          ProductDetailsWrapper(
            description: '',
            name: p.productId,
            oneTimePurchaseOfferDetails:
                const OneTimePurchaseOfferDetailsWrapper(
                  formattedPrice: '₹99.00',
                  priceAmountMicros: 99000000,
                  priceCurrencyCode: 'INR',
                ),
            productId: p.productId,
            productType: ProductType.inapp,
            title: p.productId,
          ),
    ],
  );

  @override
  Future<PurchasesResultWrapper> queryPurchases(ProductType type) async =>
      PurchasesResultWrapper(
        responseCode: BillingResponse.ok,
        billingResult: _ok,
        purchasesList: type == ProductType.inapp ? owned : const [],
      );

  @override
  Future<BillingResultWrapper> launchBillingFlow({
    required String product,
    String? offerToken,
    String? accountId,
    String? obfuscatedProfileId,
    String? oldProduct,
    String? purchaseToken,
    ReplacementMode? replacementMode,
  }) async {
    launched.add((product, accountId));
    return BillingResultWrapper(responseCode: launchAnswer);
  }

  @override
  Future<BillingResultWrapper> consumeAsync(String purchaseToken) async {
    consumed.add(purchaseToken);
    return _ok;
  }

  static PurchaseWrapper purchase(
    String token, {
    PurchaseStateWrapper state = PurchaseStateWrapper.purchased,
  }) => PurchaseWrapper(
    orderId: 'GPA.1',
    packageName: 'com.crushcall.realvideo.com',
    purchaseTime: 0,
    purchaseToken: token,
    signature: '',
    products: const ['popular'],
    isAutoRenewing: false,
    originalJson: '',
    isAcknowledged: false,
    purchaseState: state,
  );

  void answer(
    BillingResponse code, [
    List<PurchaseWrapper> purchases = const [],
  ]) => onPurchases(
    PurchasesResultWrapper(
      responseCode: code,
      billingResult: BillingResultWrapper(responseCode: code),
      purchasesList: purchases,
    ),
  );
}

void main() {
  group('buying a pack', () {
    Future<(DiamondBloc, _Api, FakeCheckout, _FakePlay)> ready({
      bool googlePlay = true,
    }) async {
      final api = _Api(googlePlay: googlePlay);
      final checkout = FakeCheckout();
      final play = _FakePlay();
      final bloc = DiamondBloc(
        repository: DiamondRepository(apiService: api),
        checkout: checkout,
        play: play,
      );
      addTearDown(bloc.close);
      bloc.add(const DiamondPackagesRequested());
      await bloc.stream.firstWhere(
        (s) => s.packsStatus == DiamondPacksStatus.success,
      );
      return (bloc, api, checkout, play);
    }

    Future<DiamondState> buy(DiamondBloc bloc) {
      bloc.add(const DiamondPurchaseRequested());
      return bloc.stream.firstWhere((s) => s.notice != null);
    }

    test('stays on Razorpay alone while the server keeps Google off', () async {
      final (bloc, api, checkout, play) = await ready(googlePlay: false);
      final done = await buy(bloc);
      expect(play.bought, isEmpty);
      expect(play.finished, 0);
      expect(checkout.opened, hasLength(1));
      expect(api.bodies.first, {'packageId': 'pk1'});
      expect(done.balance, 350);
    });

    test('paid with Google Play: shows the new balance, no Razorpay', () async {
      final (bloc, api, checkout, play) = await ready();
      play.result = const PlayPaid(
        DiamondPurchaseResponse(diamondBalance: 350, diamondsAdded: 250),
      );
      final done = await buy(bloc);
      expect(play.bought, ['popular']);
      expect(checkout.opened, isEmpty);
      expect(api.posts, isEmpty);
      expect(done.balance, 350);
      expect(done.notice!.isError, isFalse);
      expect(done.isPurchasing, isFalse);
    });

    test(
      'Razorpay picked on Google\'s screen: the order has the token',
      () async {
        final (bloc, api, checkout, play) = await ready();
        play.result = const PlayChoseRazorpay('google_token');
        final done = await buy(bloc);
        expect(api.bodies.first, {
          'packageId': 'pk1',
          'playToken': 'google_token',
        });
        expect(checkout.opened, hasLength(1));
        expect(done.balance, 350);
      },
    );

    test('Google Play not there: Razorpay opens as before', () async {
      final (bloc, api, checkout, play) = await ready();
      play.result = const PlayUnavailable();
      await buy(bloc);
      expect(api.bodies.first, {'packageId': 'pk1'});
      expect(checkout.opened, hasLength(1));
    });

    test('cancelled and failed never open Razorpay', () async {
      for (final (result, message) in [
        (const PlayCancelled(), 'Payment cancelled'),
        (const PlayFailed('No'), 'No'),
      ]) {
        final (bloc, api, checkout, play) = await ready();
        play.result = result;
        final done = await buy(bloc);
        expect(done.notice!.message, message);
        expect(done.notice!.isError, isTrue);
        expect(done.isPurchasing, isFalse);
        expect(checkout.opened, isEmpty);
        expect(api.posts, isEmpty);
      }
    });

    test('a pending payment is neither a success nor an error', () async {
      final (bloc, _, checkout, play) = await ready();
      play.result = const PlayPending();
      final done = await buy(bloc);
      expect(done.notice!.isPending, isTrue);
      expect(done.notice!.isError, isFalse);
      expect(done.balance, 0);
      expect(checkout.opened, isEmpty);
    });

    test(
      'unfinished purchases are checked with the packs and balance',
      () async {
        final (bloc, _, _, play) = await ready();
        expect(play.finished, 1);
        bloc.add(const DiamondBalanceRequested(silent: true));
        await Future<void>.delayed(Duration.zero);
        expect(play.finished, 2);
      },
    );
  });

  group('Google Play itself', () {
    late _FakeStore store;
    late GooglePlayPayments play;
    late List<(String, String)> verified;
    Object? verifyError;

    setUp(() {
      // First use without a platform, so the plugin does not register itself.
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      InAppPurchase.instance;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      InAppPurchasePlatform.instance = InAppPurchaseAndroidPlatform(
        manager: BillingClientManager(
          billingClientFactory: (onPurchases, onChoice) =>
              store = _FakeStore(onPurchases, onChoice),
        ),
      );
      verified = [];
      verifyError = null;
      play = GooglePlayPayments(
        userId: () => 'user1',
        verify: (productId, token) async {
          verified.add((productId, token));
          if (verifyError != null) throw verifyError!;
          return const DiamondPurchaseResponse(
            diamondBalance: 350,
            diamondsAdded: 250,
          );
        },
      );
    });
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    Future<void> screenOpen() async {
      while (store.launched.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
    }

    test('opens with user choice, for this user, and counts as open', () async {
      final result = play.buy('popular');
      await screenOpen();
      expect(store.mode, BillingChoiceMode.userChoiceBilling);
      expect(store.launched, [('popular', 'user1')]);
      expect(RazorpayPaymentCheckout.isCheckoutOpen, isTrue);
      store.answer(BillingResponse.userCanceled);
      expect(await result, isA<PlayCancelled>());
      expect(RazorpayPaymentCheckout.isCheckoutOpen, isFalse);
      expect(verified, isEmpty);
    });

    test(
      'a payment is checked by the server, then freed on the phone',
      () async {
        final result = play.buy('popular');
        await screenOpen();
        store.answer(BillingResponse.ok, [_FakeStore.purchase('tok1')]);
        expect((await result as PlayPaid).response.diamondBalance, 350);
        expect(verified, [('popular', 'tok1')]);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(store.consumed, ['tok1']);
      },
    );

    test('Razorpay picked: gives Google\'s token', () async {
      final result = play.buy('popular');
      await screenOpen();
      store.onChoice!(
        const UserChoiceDetailsWrapper(
          originalExternalTransactionId: '',
          externalTransactionToken: 'google_token',
          products: [],
        ),
      );
      expect((await result as PlayChoseRazorpay).token, 'google_token');
      expect(verified, isEmpty);
    });

    test('pending now, paid later in the same session', () async {
      final result = play.buy('popular');
      await screenOpen();
      store.answer(BillingResponse.ok, [
        _FakeStore.purchase('tok1', state: PurchaseStateWrapper.pending),
      ]);
      expect(await result, isA<PlayPending>());
      expect(verified, isEmpty);
      store.answer(BillingResponse.ok, [_FakeStore.purchase('tok1')]);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(verified, [('popular', 'tok1')]);
    });

    test(
      'server offline after paying: kept, and delivered next time',
      () async {
        verifyError = const ApiException('x', type: ApiErrorType.noConnection);
        final result = play.buy('popular');
        await screenOpen();
        final paid = _FakeStore.purchase('tok1');
        store
          ..owned = [paid]
          ..answer(BillingResponse.ok, [paid]);
        expect(await result, isA<PlayPending>());
        expect(store.consumed, isEmpty);

        verifyError = null;
        await play.finishOldPurchases();
        expect(verified, [('popular', 'tok1'), ('popular', 'tok1')]);
      await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(store.consumed, ['tok1']);
      },
    );

    test('a payment Google does not confirm is a failure', () async {
      verifyError = const ApiException(
        'Payment was cancelled',
        statusCode: 400,
      );
      final result = play.buy('popular');
      await screenOpen();
      store.answer(BillingResponse.ok, [_FakeStore.purchase('tok1')]);
      expect((await result as PlayFailed).message, 'Payment was cancelled');
      expect(store.consumed, isEmpty);
    });

    test('unknown pack, no Play Store or no screen: unavailable', () async {
      expect(await play.buy('new_pack'), isA<PlayUnavailable>());
      expect(await play.buy(''), isA<PlayUnavailable>());
      store.launchAnswer = BillingResponse.developerError;
      expect(await play.buy('popular'), isA<PlayUnavailable>());
      expect(GooglePlayPayments.isOpen, isFalse);
    });

    test('a phone without the Play Store is unavailable', () async {
      InAppPurchasePlatform.instance = InAppPurchaseAndroidPlatform(
        manager: BillingClientManager(
          billingClientFactory: (onPurchases, onChoice) =>
              store = _FakeStore(onPurchases, onChoice)..installed = false,
        ),
      );
      expect(await play.buy('popular'), isA<PlayUnavailable>());
      expect(store.launched, isEmpty);
    });
  });
}
