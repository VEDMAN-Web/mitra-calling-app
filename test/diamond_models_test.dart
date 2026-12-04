import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/diamond_balance_response.dart';
import 'package:mitra_user_app/data/models/diamond_package_model.dart';
import 'package:mitra_user_app/data/models/diamond_packages_response.dart';
import 'package:mitra_user_app/data/models/diamond_purchase_response.dart';

void main() {
  group('DiamondBalanceResponse', () {
    test('reads diamondBalance, strings and nested data', () {
      expect(
        DiamondBalanceResponse.fromJson({'diamondBalance': 120}).diamondBalance,
        120,
      );
      expect(
        DiamondBalanceResponse.fromJson({'balance': '7'}).diamondBalance,
        7,
      );
      expect(
        DiamondBalanceResponse.fromJson({
          'data': {'diamonds': 42},
        }).diamondBalance,
        42,
      );
    });

    test('missing balance is a parsing error', () {
      expect(
        () => DiamondBalanceResponse.fromJson({'foo': 1}),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('DiamondPackageModel', () {
    test('parses ids, prices and discount', () {
      final p = DiamondPackageModel.fromJson({
        '_id': 'a1',
        'diamonds': 8820,
        'price': 100,
        'originalPrice': '250',
        'discountPercent': 60,
      });
      expect(p.id, 'a1');
      expect(p.diamonds, 8820);
      expect(p.priceLabel, 'Free');
      expect(p.originalPriceLabel, '₹250');
      expect(p.discountPercent, 60);
    });

    test('works out the discount from prices; none without original', () {
      final p = DiamondPackageModel.fromJson({
        'id': 'b',
        'diamonds': 10,
        'priceInr': 75,
        'mrp': 100,
      });
      expect(p.discountPercent, 25);
      final q = DiamondPackageModel.fromJson({'id': 'c', 'price': 49.5});
      expect(q.discountPercent, isNull);
      expect(q.originalPriceLabel, isNull);
      expect(q.priceLabel, 'Free');
    });

    test('formats thousands', () {
      expect(DiamondPackageModel.formatPrice(1250.4), '₹1,250');
      expect(DiamondPackageModel.groupThousands('1234567'), '1,234,567');
      expect(DiamondPackageModel.groupThousands('120'), '120');
    });
  });

  group('DiamondPackagesResponse', () {
    test('accepts packages, data and a bare list', () {
      final pack = {'_id': 'x', 'diamonds': 1, 'price': 1};
      expect(
        DiamondPackagesResponse.fromJson({
          'packages': [pack],
        }).packages.single.id,
        'x',
      );
      expect(
        DiamondPackagesResponse.fromJson({
          'data': [pack],
        }).packages.length,
        1,
      );
      expect(DiamondPackagesResponse.fromJson([pack]).packages.length, 1);
      expect(DiamondPackagesResponse.fromJson({}).packages, isEmpty);
    });
  });

  group('DiamondPurchaseResponse', () {
    test('balance, added and message are optional', () {
      final r = DiamondPurchaseResponse.fromJson({
        'diamondBalance': 340,
        'message': 'Purchase successful',
        'purchased': {'diamonds': 220},
      });
      expect(r.diamondBalance, 340);
      expect(r.diamondsAdded, 220);
      expect(r.message, 'Purchase successful');

      final empty = DiamondPurchaseResponse.fromJson({});
      expect(empty.diamondBalance, isNull);
      expect(empty.message, isNull);
    });
  });
}
