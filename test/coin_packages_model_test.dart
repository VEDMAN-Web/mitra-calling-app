import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/data/models/coin_packages_response.dart';

void main() {
  final json = {
    'packages': [
      {'id': 'starter', 'coins': 100, 'label': 'Starter', 'priceInr': 49},
      {
        'id': 'extra_value',
        'coins': 600,
        'label': 'Extra value',
        'priceInr': 199,
        'bestValue': true,
      },
    ],
  };

  test('parses packages; bestValue defaults to false', () {
    final r = CoinPackagesResponse.fromJson(json);
    expect(r.packages.length, 2);
    expect(r.packages[0].bestValue, false);
    expect(r.packages[1].bestValue, true);
    expect(r.packages[1].priceLabel, '₹199');
    expect(r.packages[1].coins, 600);
  });

  test('toJson round-trips', () {
    final r = CoinPackagesResponse.fromJson(json);
    expect(CoinPackagesResponse.fromJson(r.toJson()), r);
  });

  test('missing list or bad items are tolerated', () {
    expect(CoinPackagesResponse.fromJson({}).packages, isEmpty);
    final r = CoinPackagesResponse.fromJson({
      'packages': [
        5,
        null,
        {'coins': '30', 'priceInr': 9.5, 'bestValue': 'x'},
      ],
    });
    expect(r.packages.single.coins, 30);
    expect(r.packages.single.priceLabel, '₹9.5');
    expect(r.packages.single.bestValue, false);
  });
}
