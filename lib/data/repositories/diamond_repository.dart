import 'dart:async';

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_service.dart';
import '../models/diamond_balance_response.dart';
import '../models/diamond_history_response.dart';
import '../models/diamond_packages_response.dart';
import '../models/diamond_purchase_response.dart';
import '../models/razorpay_order_response.dart';

class DiamondRepository {
  DiamondRepository({required ApiService apiService}) : _api = apiService;

  final ApiService _api;
  final StreamController<int> _balanceController =
      StreamController<int>.broadcast();

  int? _latestBalance;
  int _requestSeq = 0;
  int _appliedSeq = 0;
  int _mutationVersion = 0;

  /// Latest server-confirmed diamond balance known to the app, or null before
  /// the first balance response / after logout.
  int? get latestBalance => _latestBalance;

  /// Broadcasts every confirmed diamond balance update (API fetch, purchase,
  /// gift deduction, live call deduction) so every screen updates instantly.
  Stream<int> get balanceUpdates => _balanceController.stream;

  /// Publishes an authoritative balance update (e.g. from socket deduction,
  /// gift API, call:end ack, or purchase verify) to all listeners immediately.
  /// Bumps [_mutationVersion] so any older in-flight GET response cannot
  /// overwrite this newer value.
  void publishBalance(int balance) {
    _mutationVersion++;
    _latestBalance = balance;
    if (!_balanceController.isClosed) {
      _balanceController.add(balance);
    }
  }

  /// Clears the cached balance (logout / account deletion).
  void resetBalance() {
    _mutationVersion++;
    _appliedSeq = _requestSeq;
    _latestBalance = null;
  }

  /// Releases the internal stream controller.
  void dispose() {
    if (!_balanceController.isClosed) {
      _balanceController.close();
    }
  }

  /// Throws `ApiException` on failure. The Bearer token is attached by the
  /// Dio interceptor.
  Future<DiamondBalanceResponse> getBalance() async {
    final reqSeq = ++_requestSeq;
    final mutVer = _mutationVersion;
    final response = await _api.get(ApiEndpoints.diamondBalance);
    final parsed = DiamondBalanceResponse.fromJson(response.data);
    if (mutVer == _mutationVersion && reqSeq >= _appliedSeq) {
      _appliedSeq = reqSeq;
      _latestBalance = parsed.diamondBalance;
      if (!_balanceController.isClosed) {
        _balanceController.add(parsed.diamondBalance);
      }
    }
    return parsed;
  }

  Future<DiamondPackagesResponse> getPackages() async {
    final response = await _api.get(ApiEndpoints.diamondPackages);
    return DiamondPackagesResponse.fromJson(response.data);
  }

  Future<DiamondHistoryResponse> getHistory({
    int page = 1,
    int limit = 20,
    String type = 'purchase,gift_sent,call_deduction',
  }) async {
    final response = await _api.get(
      ApiEndpoints.diamondHistory,
      queryParameters: {'page': page, 'limit': limit, 'type': type},
    );
    return DiamondHistoryResponse.fromJson(response.data);
  }

  /// Buys the package with [packageId] (taken from the packages API).
  Future<DiamondPurchaseResponse> purchase(String packageId) async {
    final response = await _api.post(
      ApiEndpoints.diamondPurchase,
      data: {'packageId': packageId},
    );
    final parsed = DiamondPurchaseResponse.fromJson(response.data);
    final balance = parsed.diamondBalance;
    if (balance != null) publishBalance(balance);
    return parsed;
  }

  /// Creates a Razorpay order for [packageId]; the server sets the price.
  /// [playToken] is set when the user picked Razorpay on Google's screen.
  Future<RazorpayOrderResponse> createRazorpayOrder(
    String packageId, {
    String? playToken,
  }) async {
    final response = await _api.post(
      ApiEndpoints.diamondRazorpayOrder,
      data: {'packageId': packageId, 'playToken': ?playToken},
    );
    return RazorpayOrderResponse.fromJson(response.data);
  }

  /// Sends Razorpay Checkout's result to the server, which checks it and
  /// adds the diamonds once.
  Future<DiamondPurchaseResponse> verifyRazorpayPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    final response = await _api.post(
      ApiEndpoints.diamondRazorpayVerify,
      data: {
        'razorpayOrderId': orderId,
        'razorpayPaymentId': paymentId,
        'razorpaySignature': signature,
      },
    );
    final parsed = DiamondPurchaseResponse.fromJson(response.data);
    final balance = parsed.diamondBalance;
    if (balance != null) publishBalance(balance);
    return parsed;
  }

  /// Sends a Google Play purchase to the server, which checks it with Google
  /// and adds the diamonds once.
  Future<DiamondPurchaseResponse> verifyGooglePlayPurchase(
    String productId,
    String purchaseToken,
  ) async {
    final response = await _api.post(
      ApiEndpoints.diamondGoogleVerify,
      data: {'productId': productId, 'purchaseToken': purchaseToken},
    );
    final parsed = DiamondPurchaseResponse.fromJson(response.data);
    final balance = parsed.diamondBalance;
    if (balance != null) publishBalance(balance);
    return parsed;
  }
}
