import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_config.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/discover_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';

const _sample = {
  'page': 1,
  'limit': 2,
  'profiles': [
    {
      'id': '6b051720a391c23dc96bfa28',
      'name': 'Nisha',
      'age': 29,
      'bio': "Hi, I'm Nisha!",
      'avatarUrl': '/uploads/partners/dummy-girl-19.jpg',
      'selfieImageUrl': 'https://rm8gcwsk-5000.inc1.devtunnels.ms/uploads/partners/dummy-girl-19.jpg',
      'languages': ['English', 'Hindi'],
      'isOnline': true,
      'isFavorited': false,
    },
    {'id': 'b', 'name': 'Trisha', 'age': 30},
  ],
};

void main() {
  group('DiscoverResponse', () {
    test('parses the real API shape', () {
      final r = DiscoverResponse.fromJson(_sample);
      expect(r.page, 1);
      expect(r.limit, 2);
      expect(r.profiles, hasLength(2));

      final p = r.profiles.first;
      expect(p.name, 'Nisha');
      expect(p.age, 29);
      expect(p.isOnline, isTrue);
      expect(p.isFavorited, isFalse);
      expect(p.languages, ['English', 'Hindi']);
      expect(p.title, 'Nisha, 29');
      expect(p.displayId, 'ID C96BFA28');
    });

    test('hasMore is true only for a full page', () {
      expect(DiscoverResponse.fromJson(_sample).hasMore, isTrue);
      expect(
        DiscoverResponse.fromJson({'page': 3, 'limit': 10, 'profiles': []})
            .hasMore,
        isFalse,
      );
    });

    test('is null-safe for missing or wrongly typed fields', () {
      final r = DiscoverResponse.fromJson({
        'profiles': [
          {'id': 5, 'name': null, 'age': 'x', 'languages': 'English'},
          'not a map',
        ],
      });
      expect(r.profiles, hasLength(1));
      final p = r.profiles.single;
      expect(p.id, '');
      expect(p.name, '');
      expect(p.age, 0);
      expect(p.languages, isEmpty);
      expect(p.isOnline, isFalse);
      expect(p.imageUrl, isNull);
      expect(DiscoverResponse.fromJson({}).profiles, isEmpty);
    });

    test('rejects a non-object body', () {
      expect(
        () => DiscoverResponse.fromJson([1, 2]),
        throwsA(isA<ApiException>()),
      );
    });

    test('toJson round-trips', () {
      final r = DiscoverResponse.fromJson(_sample);
      expect(DiscoverResponse.fromJson(r.toJson()), r);
    });
  });

  group('ProfileModel image URL', () {
    test('resolves a relative avatarUrl against the base URL', () {
      final p = ProfileModel.fromJson({
        'id': 'a',
        'name': 'A',
        'avatarUrl': '/uploads/partners/x.jpg',
      });
      expect(p.imageUrl, ApiConfig.resolveUrl('/uploads/partners/x.jpg'));
    });

    test('keeps absolute URLs and falls back to selfieImageUrl', () {
      final p = ProfileModel.fromJson({
        'id': 'a',
        'name': 'A',
        'selfieImageUrl': 'https://cdn.test/a.jpg',
      });
      expect(p.imageUrl, 'https://cdn.test/a.jpg');
    });

    test('has no image when both URLs are empty', () {
      expect(ProfileModel.fromJson({'id': 'a', 'name': 'A'}).imageUrl, isNull);
    });
  });
}
