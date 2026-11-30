import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/coin_purchase_response.dart';

void main() {
  test('parses balance and purchased details, round-trips', () {
    final r = CoinPurchaseResponse.fromJson({
      'coinBalance': 340,
      'purchased': {'id': 'starter', 'label': 'Starter', 'coins': 100},
    });
    expect(r.coinBalance, 340);
    expect(r.purchased?.id, 'starter');
    expect(r.purchased?.coins, 100);
    expect(CoinPurchaseResponse.fromJson(r.toJson()), r);
  });

  test('purchased is optional', () {
    final r = CoinPurchaseResponse.fromJson({'coinBalance': 5});
    expect(r.purchased, isNull);
  });

  test('missing coinBalance is a parsing error', () {
    expect(
      () => CoinPurchaseResponse.fromJson({'purchased': {}}),
      throwsA(isA<ApiException>()),
    );
  });
}
