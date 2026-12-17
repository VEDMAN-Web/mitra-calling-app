import 'dart:async';

import '../../core/network/api_client.dart';
import '../../core/network/socket_events.dart';
import '../../core/network/socket_service.dart';
import '../../core/utils/json_parsing.dart';
import '../models/call_models.dart';
import '../models/paginated_list.dart';
import '../models/wallet_models.dart';
import '../services/wallet_api_service.dart';

/// Wallet balance, ledger, payout details, withdrawals, and realtime
/// wallet/payout/gift events.
class WalletRepository {
  WalletRepository({required this._api, this._socket});

  factory WalletRepository.fromClient(
    ApiClient client, {
    SocketService? socket,
  }) => WalletRepository(api: WalletApiService(client), socket: socket);

  final WalletApiService _api;
  final SocketService? _socket;
  final StreamController<PartnerNotificationEvent> _pushNotifications =
      StreamController<PartnerNotificationEvent>.broadcast();
  final StreamController<void> _walletChanged =
      StreamController<void>.broadcast();

  /// Fires when wallet or payout-account state changes locally (e.g. saved
  /// payout account) so open screens can refresh.
  Stream<void> get walletChanged => _walletChanged.stream;

  void notifyWalletChanged() {
    if (!_walletChanged.isClosed) _walletChanged.add(null);
  }

  /// Real-time `notification:new` events from Socket.IO plus any OneSignal
  /// push payloads forwarded via [handlePushNotification].
  Stream<PartnerNotificationEvent> get notifications {
    final socket = _socket;
    if (socket == null) return _pushNotifications.stream;
    return Stream<PartnerNotificationEvent>.multi((controller) {
      final sub1 = socket
          .on(SocketEvents.notificationNew)
          .map(PartnerNotificationEvent.tryParse)
          .where((e) => e != null)
          .cast<PartnerNotificationEvent>()
          .listen(controller.add, onError: controller.addError);
      final sub2 = _pushNotifications.stream.listen(
        controller.add,
        onError: controller.addError,
      );
      controller.onCancel = () async {
        await sub1.cancel();
        await sub2.cancel();
      };
    }, isBroadcast: true);
  }

  /// Forwards a OneSignal (or local) push notification payload into
  /// [notifications].
  void handlePushNotification(Map<String, dynamic> payload) {
    final parsed = PartnerNotificationEvent.tryParse(payload);
    if (parsed != null && !_pushNotifications.isClosed) {
      _pushNotifications.add(parsed);
    }
  }

  /// Real-time `gift:received` socket events.
  Stream<GiftReceivedEvent> get giftReceivedEvents {
    final socket = _socket;
    if (socket == null) return const Stream.empty();
    return socket
        .on(SocketEvents.giftReceived)
        .map(GiftReceivedEvent.tryParse)
        .where((e) => e != null)
        .cast<GiftReceivedEvent>();
  }

  /// Real-time `call:earning_credited` socket events.
  Stream<CallEarningCredited> get callEarningEvents {
    final socket = _socket;
    if (socket == null) return const Stream.empty();
    return socket
        .on(SocketEvents.callEarningCredited)
        .map(CallEarningCredited.tryParse)
        .where((e) => e != null)
        .cast<CallEarningCredited>();
  }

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
    notifyWalletChanged();
    return account ?? PayoutAccount(method: input.method, upiId: input.upiId);
  }

  Future<WithdrawalRequest> requestWithdrawal(int amountPaise) async {
    final json = Json.map(await _api.requestWithdrawal(amountPaise));
    final inner = Json.pick(json, const ['request', 'withdrawal']);
    final request = WithdrawalRequest.fromJson(
      inner is Map ? Json.map(inner) : json,
    );
    notifyWalletChanged();
    return request;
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
