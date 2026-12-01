import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';

/// Partner Wallet endpoints.
class WalletApiService {
  const WalletApiService(this._client);

  final ApiClient _client;

  Future<dynamic> getWallet() => _client.get(ApiEndpoints.wallet);

  Future<dynamic> getTransactions({required int page, required int limit}) =>
      _client.get(
        ApiEndpoints.walletTransactions,
        query: {'page': page, 'limit': limit},
      );

  Future<dynamic> getPayoutAccount() => _client.get(ApiEndpoints.payoutAccount);

  Future<dynamic> savePayoutAccount(Map<String, dynamic> body) =>
      _client.put(ApiEndpoints.payoutAccount, data: body);

  Future<dynamic> requestWithdrawal(int amountPaise) => _client.post(
    ApiEndpoints.withdrawals,
    data: {'amountPaise': amountPaise},
  );

  Future<dynamic> getWithdrawals({required int page, required int limit}) =>
      _client.get(
        ApiEndpoints.withdrawals,
        query: {'page': page, 'limit': limit},
      );
}
