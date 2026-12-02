import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_config.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/partner_details_response.dart';
import 'package:mitra_user_app/data/models/profile_media.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';

void main() {
  const assets = [
    'https://rm8gcwsk-5000.inc1.devtunnels.ms/uploads/partners/woman-thumb-35.jpg',
    'https://rm8gcwsk-5000.inc1.devtunnels.ms/uploads/partners/woman-full-20.jpg',
    'https://rm8gcwsk-5000.inc1.devtunnels.ms/uploads/partners/woman-med-29.jpg',
  ];
  const sample = {
    'profile': {
      'id': '6b07b426cb5ad4c978a9e812',
      'name': 'Jhanvi',
      'age': 30,
      'bio': "Hi, I'm Jhanvi! Let's chat 😊",
      'avatarUrl': '/uploads/partners/dummy-girl-3.jpg',
      'assets': assets,
      'selfieImageUrl': 'https://rm8gcwsk-5000.inc1.devtunnels.ms/uploads/partners/woman-thumb-9.jpg',
      'previewUrl': 'https://drive.google.com/file/d/1p75HBwdbtQjqtFKnCQMms5f1g0g4EBud/view?usp=drivesdk',
      'languages': ['English', 'Hindi'],
      'isOnline': false,
      'isVip': false,
      'isFavorited': false,
      'createdAt': '2026-11-26T04:23:02.921Z',
    },
  };

  test('parses every field of the details response', () {
    final p = PartnerDetailsResponse.fromJson(sample).profile;
    expect(p.id, '6b07b426cb5ad4c978a9e812');
    expect(p.name, 'Jhanvi');
    expect(p.age, 30);
    expect(p.bio, "Hi, I'm Jhanvi! Let's chat 😊");
    expect(p.avatarUrl, '/uploads/partners/dummy-girl-3.jpg');
    expect(p.assets, assets);
    expect(p.selfieImageUrl, endsWith('woman-thumb-9.jpg'));
    expect(p.previewUrl, contains('1p75HBwdbtQjqtFKnCQMms5f1g0g4EBud'));
    expect(p.languages, ['English', 'Hindi']);
    expect(p.isOnline, isFalse);
    expect(p.isVip, isFalse);
    expect(p.isFavorited, isFalse);
    expect(p.createdAt, DateTime.utc(2026, 11, 26, 4, 23, 2, 921));
  });

  test('media: video first, then all assets in order', () {
    final media = PartnerDetailsResponse.fromJson(sample).profile.media;
    expect(media, hasLength(4));
    expect(media.first.isVideo, isTrue);
    expect(
      media.first.url,
      'https://drive.usercontent.google.com/download'
      '?id=1p75HBwdbtQjqtFKnCQMms5f1g0g4EBud&export=download&confirm=t',
    );
    expect(media.skip(1).map((m) => m.url), assets);
    expect(media.skip(1).every((m) => !m.isVideo), isTrue);
  });

  test('without a video the images come first; any number of assets', () {
    const p = ProfileModel(
      id: 'x',
      name: 'X',
      assets: [
        '/uploads/a.jpg',
        ' ',
        'https://h/b.jpg',
        'https://h/c.jpg',
        'https://h/d.jpg',
      ],
    );
    expect(p.media.map((m) => m.url), [
      ApiConfig.resolveUrl('/uploads/a.jpg'),
      'https://h/b.jpg',
      'https://h/c.jpg',
      'https://h/d.jpg',
    ]);
    expect(p.media.any((m) => m.isVideo), isFalse);
    expect(const ProfileModel(id: 'x', name: 'X').media, isEmpty);
  });

  test('missing / null fields fall back safely', () {
    final p = PartnerDetailsResponse.fromJson({
      'profile': {
        'id': 'abc',
        'name': null,
        'age': '27',
        'assets': null,
        'languages': ['English', 3, null],
        'isOnline': null,
        'createdAt': 'not a date',
      },
    }).profile;
    expect(p.name, '');
    expect(p.age, 27);
    expect(p.assets, isEmpty);
    expect(p.languages, ['English']);
    expect(p.isOnline, isFalse);
    expect(p.createdAt, isNull);
    expect(p.media, isEmpty);
  });

  test('a body without a profile is a parsing error', () {
    for (final body in <Object?>[
      null,
      'x',
      <String, dynamic>{},
      {'profile': <String, dynamic>{}},
    ]) {
      expect(
        () => PartnerDetailsResponse.fromJson(body),
        throwsA(
          isA<ApiException>().having(
            (e) => e.type,
            'type',
            ApiErrorType.parsing,
          ),
        ),
      );
    }
  });
}
