import '../../core/network/api_endpoints.dart';
import '../../core/network/api_service.dart';
import '../models/diamond_balance_response.dart';
import '../models/diamond_packages_response.dart';
import '../models/diamond_purchase_response.dart';

class DiamondRepository {
  DiamondRepository({required ApiService apiService}) : _api = apiService;

  final ApiService _api;

  /// Throws `ApiException` on failure. The Bearer token is attached by the
  /// Dio interceptor.
  Future<DiamondBalanceResponse> getBalance() async {
    final response = await _api.get(ApiEndpoints.diamondBalance);
    return DiamondBalanceResponse.fromJson(response.data);
  }

  Future<DiamondPackagesResponse> getPackages() async {
    final response = await _api.get(ApiEndpoints.diamondPackages);
    return DiamondPackagesResponse.fromJson(response.data);
  }

  /// Buys the package with [packageId] (taken from the packages API).
  Future<DiamondPurchaseResponse> purchase(String packageId) async {
    final response = await _api.post(
      ApiEndpoints.diamondPurchase,
      data: {'packageId': packageId},
    );
    return DiamondPurchaseResponse.fromJson(response.data);
  }
}
