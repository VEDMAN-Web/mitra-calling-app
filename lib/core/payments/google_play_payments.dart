import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../../data/models/diamond_purchase_response.dart';
import '../constants/app_strings.dart';
import '../network/api_exception.dart';

/// Result of one purchase on Google's payment screen.
sealed class PlayResult {
  const PlayResult();
}

/// Paid with Google Play; the server has added the diamonds.
class PlayPaid extends PlayResult {
  const PlayPaid(this.response);

  final DiamondPurchaseResponse response;
}

/// The user picked our own payment (Razorpay) on Google's screen. [token]
/// goes to the server, which must report the sale to Google.
class PlayChoseRazorpay extends PlayResult {
  const PlayChoseRazorpay(this.token);

  final String token;
}

class PlayCancelled extends PlayResult {
  const PlayCancelled();
}

/// Paid, but not complete or not confirmed yet. The diamonds are added later
/// by [PlayPayments.finishOldPurchases].
class PlayPending extends PlayResult {
  const PlayPending();
}

class PlayFailed extends PlayResult {
  const PlayFailed(this.message);

  final String message;
}

/// Google Play could not be opened (no Play Store, unknown product...).
/// Nothing was paid.
class PlayUnavailable extends PlayResult {
  const PlayUnavailable();
}

/// Google Play payments. Abstract so the bloc can be tested without the
/// plugin.
abstract class PlayPayments {
  /// Opens Google's payment screen for [productId] and waits for the outcome.
  Future<PlayResult> buy(String productId);

  /// Delivers purchases that were paid but never confirmed with the server,
  /// e.g. because the app was closed or offline.
  Future<void> finishOldPurchases();
}

/// Google Play Billing with "user choice": Google's own screen offers our
/// payment (Razorpay) next to Google Play. Connects to the Play Store only
/// when first used, so nothing happens while the server keeps it off.
class GooglePlayPayments implements PlayPayments {
  GooglePlayPayments({required this._userId, required this._verify});

  static const Duration _timeout = Duration(seconds: 6);

  static bool _isOpen = false;

  /// True while Google's payment screen is covering the app.
  static bool get isOpen => _isOpen;

  final String? Function() _userId;
  final Future<DiamondPurchaseResponse> Function(
    String productId,
    String purchaseToken,
  )
  _verify;

  bool _listening = false;
  bool _connected = false;
  Completer<PlayResult>? _buying;
  Future<void>? _finishing;

  InAppPurchase get _store => InAppPurchase.instance;

  InAppPurchaseAndroidPlatformAddition get _android =>
      _store.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();

  Future<void> _connect() async {
    if (!_listening) {
      _listening = true;
      _store.purchaseStream.listen(_onPurchases);
      _android.userChoiceDetailsStream.listen(
        (choice) => _answer(PlayChoseRazorpay(choice.externalTransactionToken)),
      );
    }
    if (_connected) return;
    // The plugin starts connecting without user choice on first use. Wait for
    // that, or it would ignore the switch.
    await _store.isAvailable();
    await _android.setBillingChoice(BillingChoiceMode.userChoiceBilling);
    _connected = await _store.isAvailable();
    if (!_connected) throw StateError('Google Play is not available');
  }

  @override
  Future<PlayResult> buy(String productId) async {
    if (defaultTargetPlatform != TargetPlatform.android || productId.isEmpty) {
      return const PlayUnavailable();
    }
    try {
      await _connect().timeout(_timeout);
      final found = await _store
          .queryProductDetails({productId})
          .timeout(_timeout);
      final product = found.productDetails
          .where((p) => p.id == productId)
          .firstOrNull;
      if (product == null) return const PlayUnavailable();
      // Google does not sell a pack again while an earlier purchase of it is
      // still open.
      await finishOldPurchases();

      final buying = _buying = Completer<PlayResult>();
      _isOpen = true;
      final opened = await _store.buyConsumable(
        purchaseParam: PurchaseParam(
          productDetails: product,
          applicationUserName: _userId(),
        ),
        // The server marks it as used, after adding the diamonds.
        autoConsume: false,
      );
      if (!opened) _answer(const PlayUnavailable());
      return await buying.future;
    } catch (_) {
      _answer(const PlayUnavailable());
      return const PlayUnavailable();
    }
  }

  /// Ends the running [buy], if any; the first answer counts.
  void _answer(FutureOr<PlayResult> result) {
    _isOpen = false;
    final buying = _buying;
    _buying = null;
    if (buying != null) buying.complete(result);
  }

  void _onPurchases(List<PurchaseDetails> purchases) {
    for (final p in purchases) {
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          // Also comes without a running buy(), when a pending payment is
          // completed later.
          _answer(_deliver(p));
        case PurchaseStatus.pending:
          _answer(const PlayPending());
        case PurchaseStatus.canceled:
          _answer(const PlayCancelled());
        case PurchaseStatus.error:
          _answer(PlayFailed(AppStrings.somethingWentWrong));
      }
    }
  }

  /// Sends the purchase to the server, which checks it with Google and adds
  /// the diamonds once.
  Future<PlayResult> _deliver(PurchaseDetails purchase) async {
    final token = purchase.verificationData.serverVerificationData;
    if (token.isEmpty) return const PlayPending();
    try {
      final response = await _verify(purchase.productID, token);
      // Already marked as used by the server; this tells the phone too, so
      // the same pack can be bought again right away.
      _android.consumePurchase(purchase).ignore();
      return PlayPaid(response);
    } on ApiException catch (e) {
      // 400: Google says this was not paid. Anything else is tried again.
      return e.statusCode == 400 ? PlayFailed(e.message) : const PlayPending();
    } catch (_) {
      return const PlayPending();
    }
  }

  @override
  Future<void> finishOldPurchases() => _finishing ??= _finishOldPurchases()
      .whenComplete(() => _finishing = null);

  Future<void> _finishOldPurchases() async {
    if (defaultTargetPlatform != TargetPlatform.android || _buying != null) {
      return;
    }
    try {
      await _connect().timeout(_timeout);
      final past = await _android.queryPastPurchases().timeout(_timeout);
      for (final p in past.pastPurchases) {
        if (p.status == PurchaseStatus.purchased) await _deliver(p);
      }
    } catch (_) {
      // Tried again the next time the packs or the balance are loaded.
    }
  }
}
