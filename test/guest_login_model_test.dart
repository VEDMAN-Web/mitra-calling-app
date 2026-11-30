import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/guest_login_response.dart';

const _json = {
  'token': 'abc.def.ghi',
  'user': {
    'isGuest': true,
    'name': 'Guest explorer 7039',
    'coinBalance': 100,
    'favorites': ['f1', 'f2'],
    '_id': '6b054efbe1538957a52faba0',
    'createdAt': '2026-11-24T08:46:51.771Z',
    '__v': 0,
  },
};

void main() {
  test('parses every field of the guest-login response', () {
    final r = GuestLoginResponse.fromJson(_json);
    expect(r.token, 'abc.def.ghi');
    expect(r.user.id, '6b054efbe1538957a52faba0');
    expect(r.user.name, 'Guest explorer 7039');
    expect(r.user.isGuest, true);
    expect(r.user.coinBalance, 100);
    expect(r.user.favorites, ['f1', 'f2']);
    expect(r.user.createdAt, DateTime.utc(2026, 11, 24, 8, 46, 51, 771));
    expect(r.user.version, 0);
  });

  test('toJson round-trips', () {
    final r = GuestLoginResponse.fromJson(_json);
    expect(GuestLoginResponse.fromJson(r.toJson()), r);
    expect(r.toJson()['user'], containsPair('_id', '6b054efbe1538957a52faba0'));
  });

  test('missing or wrong-typed user fields fall back safely', () {
    final r = GuestLoginResponse.fromJson({
      'token': 't',
      'user': {'coinBalance': '40', 'favorites': null, 'createdAt': 5},
    });
    expect(r.user.coinBalance, 40);
    expect(r.user.favorites, isEmpty);
    expect(r.user.createdAt, isNull);
    expect(r.user.name, '');
  });

  test('a missing token is a parsing error', () {
    expect(
      () => GuestLoginResponse.fromJson({'user': {}}),
      throwsA(isA<ApiException>()),
    );
  });
}
