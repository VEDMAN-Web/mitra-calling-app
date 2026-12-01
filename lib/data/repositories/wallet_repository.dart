import '../../core/network/api_client.dart';
import '../../core/utils/json_parsing.dart';
import '../models/paginated_list.dart';
import '../models/wallet_models.dart';
import '../services/wallet_api_service.dart';

/// Wallet balance, ledger, payout details and withdrawals.
class WalletRepository {
  WalletRepository({required this._api});

  factory WalletRepository.fromClient(ApiClient client) =>
      WalletRepository(api: WalletApiService(client));

  final WalletApiService _api;

  Future<WalletSummary> fetchWallet() async =>
      WalletSummary.fromJson(Json.map(await _api.getWallet()));

  Future<PaginatedList<WalletTransaction>> fetchTransactions({
    int page = 1,
    int limit = 20,
  }) async => PaginatedList.fromJson(
    await _api.getTransactions(page: page, limit: limit),
    itemsKey: 'transactions',
    itemFromJson: WalletTransaction.fromJson,
    fallbackPage: page,
    fallbackLimit: limit,
  );

  /// Null when the partner has never saved payout details.
  Future<PayoutAccount?> fetchPayoutAccount() async =>
      _accountFrom(await _api.getPayoutAccount());

  Future<PayoutAccount> savePayoutAccount(PayoutAccountInput input) async {
    final account = _accountFrom(await _api.savePayoutAccount(input.toJson()));
    return account ?? PayoutAccount(method: input.method, upiId: input.upiId);
  }

  Future<WithdrawalRequest> requestWithdrawal(int amountPaise) async {
    final json = Json.map(await _api.requestWithdrawal(amountPaise));
    final inner = Json.pick(json, const ['request', 'withdrawal']);
    return WithdrawalRequest.fromJson(inner is Map ? Json.map(inner) : json);
  }

  Future<PaginatedList<WithdrawalRequest>> fetchWithdrawals({
    int page = 1,
    int limit = 20,
  }) async => PaginatedList.fromJson(
    await _api.getWithdrawals(page: page, limit: limit),
    itemsKey: 'requests',
    itemFromJson: WithdrawalRequest.fromJson,
    fallbackPage: page,
    fallbackLimit: limit,
  );

  PayoutAccount? _accountFrom(Object? body) {
    final json = Json.map(body);
    if (json.containsKey('account')) {
      final account = json['account'];
      return account is Map ? PayoutAccount.fromJson(Json.map(account)) : null;
    }
    return json.containsKey('method') ? PayoutAccount.fromJson(json) : null;
  }
}
