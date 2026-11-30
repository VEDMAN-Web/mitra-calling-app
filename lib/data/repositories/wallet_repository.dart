import '../../core/network/api_endpoints.dart';
import '../../core/network/api_service.dart';
import '../models/coin_balance_response.dart';
import '../models/coin_packages_response.dart';
import '../models/coin_purchase_response.dart';

class WalletRepository {
  WalletRepository({required ApiService apiService}) : _api = apiService;

  final ApiService _api;

  /// Throws `ApiException` on failure. The Bearer token is attached by the
  /// Dio interceptor.
  Future<CoinBalanceResponse> getBalance() async {
    final response = await _api.get(ApiEndpoints.coinBalance);
    return CoinBalanceResponse.fromJson(response.data);
  }

  /// Buys the package with [packageId] (taken from the packages API).
  Future<CoinPurchaseResponse> purchase(String packageId) async {
    final response = await _api.post(
      ApiEndpoints.coinPurchase,
      data: {'packageId': packageId},
    );
    return CoinPurchaseResponse.fromJson(response.data);
  }

  Future<CoinPackagesResponse> getCoinPackages() async {
    final response = await _api.get(ApiEndpoints.coinPackages);
    return CoinPackagesResponse.fromJson(response.data);
  }
}
