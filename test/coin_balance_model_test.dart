import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/coin_balance_response.dart';

void main() {
  test('parses and round-trips', () {
    final r = CoinBalanceResponse.fromJson({'coinBalance': 100});
    expect(r.coinBalance, 100);
    expect(CoinBalanceResponse.fromJson(r.toJson()), r);
    expect(CoinBalanceResponse.fromJson({'coinBalance': '7'}).coinBalance, 7);
  });

  test('a body without a balance is a parsing error', () {
    expect(
      () => CoinBalanceResponse.fromJson({}),
      throwsA(isA<ApiException>()),
    );
    expect(
      () => CoinBalanceResponse.fromJson('x'),
      throwsA(isA<ApiException>()),
    );
  });
}
