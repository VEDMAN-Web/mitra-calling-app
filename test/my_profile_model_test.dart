import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/data/models/my_profile_response.dart';
import 'package:mitra_user_app/data/models/update_profile_request.dart';
import 'package:mitra_user_app/data/models/update_profile_response.dart';

const _user = {
  '_id': 'u1',
  'isGuest': true,
  'name': 'Sumit',
  'coinBalance': 100,
  'diamondBalance': 150,
  'favorites': [],
  'age': 25,
  'imageUrl': 'https://host/uploads/users/a.png',
};

void main() {
  test('GET response: user + totalFavorites, round-trips', () {
    final r = MyProfileResponse.fromJson({'user': _user, 'totalFavorites': 4});
    expect(r.totalFavorites, 4);
    expect(r.user.age, 25);
    expect(r.user.diamondBalance, 150);
    expect(r.user.displayImageUrl, 'https://host/uploads/users/a.png');
    expect(MyProfileResponse.fromJson(r.toJson()), r);
  });

  test('missing totalFavorites falls back; relative image gets the host', () {
    final r = MyProfileResponse.fromJson({
      'user': {
        'favorites': ['a', 'b'],
        'imageUrl': '/uploads/x.png',
      },
    });
    expect(r.totalFavorites, 2);
    expect(r.user.displayImageUrl, endsWith('/uploads/x.png'));
    expect(r.user.displayImageUrl, startsWith('http'));
  });

  test('PATCH response parses and a body without user fails', () {
    expect(UpdateProfileResponse.fromJson({'user': _user}).user.name, 'Sumit');
    expect(() => UpdateProfileResponse.fromJson({}), throwsA(anything));
  });

  test('request only sends the fields that are set', () {
    expect(const UpdateProfileRequest().isEmpty, true);
    expect(const UpdateProfileRequest(name: 'A', age: 20).fields, {
      'name': 'A',
      'age': '20',
    });
  });
}
