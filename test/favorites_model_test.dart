import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/data/models/favorites_response.dart';

Map<String, dynamic> _p(int i) => {
  'id': 'id$i',
  'name': 'N$i',
  'age': 20,
  'bio': 'b',
  'selfieImageUrl': 'https://h/x$i.jpg',
  'languages': ['English'],
  'isOnline': true,
  'isFavorited': true,
};

void main() {
  test('parses every field and round-trips', () {
    final r = FavoritesResponse.fromJson({
      'page': 1,
      'limit': 2,
      'total': 5,
      'profiles': [_p(1), _p(2)],
    });
    expect(r.total, 5);
    expect(r.profiles.first.imageUrl, 'https://h/x1.jpg');
    expect(r.profiles.first.isFavorited, true);
    expect(r.profiles.first.languages, ['English']);
    expect(FavoritesResponse.fromJson(r.toJson()), r);
  });

  test('hasMore is decided by total', () {
    FavoritesResponse make(int page, int total, int n) =>
        FavoritesResponse.fromJson({
          'page': page,
          'limit': 10,
          'total': total,
          'profiles': [for (var i = 0; i < n; i++) _p(i)],
        });
    expect(make(1, 25, 10).hasMore, true);
    expect(make(2, 25, 10).hasMore, true);
    expect(make(3, 25, 5).hasMore, false);
    // A full last page with an exact total must not ask for another page.
    expect(make(1, 10, 10).hasMore, false);
    expect(make(1, 0, 0).hasMore, false);
  });

  test('without total a full page means maybe more', () {
    final r = FavoritesResponse.fromJson({
      'page': 1,
      'limit': 2,
      'profiles': [_p(1), _p(2)],
    });
    expect(r.total, isNull);
    expect(r.hasMore, true);
  });
}
