import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_config.dart';
import 'package:mitra_user_app/data/models/chat_preview.dart';

void main() {
  group('ChatPreview.fromJson avatar', () {
    test('a server-relative avatarUrl is resolved to a full URL', () {
      final chat = ChatPreview.fromJson({
        'id': 'c1',
        'other': {
          'id': 'p1',
          'name': 'Nisha',
          'avatarUrl': '/uploads/partners/nisha.jpg',
        },
        'lastMessage': {'text': 'hi'},
      });
      expect(chat.avatar, ApiConfig.resolveUrl('/uploads/partners/nisha.jpg'));
      expect(chat.avatar.startsWith('http'), isTrue);
    });

    test('an already-absolute avatarUrl is kept as is', () {
      final chat = ChatPreview.fromJson({
        'id': 'c1',
        'other': {
          'id': 'p1',
          'name': 'Nisha',
          'avatarUrl': 'https://cdn.test/nisha.jpg',
        },
      });
      expect(chat.avatar, 'https://cdn.test/nisha.jpg');
    });

    test('a missing / empty avatarUrl stays empty (placeholder shows)', () {
      expect(
        ChatPreview.fromJson({
          'id': 'c1',
          'other': {'id': 'p1', 'name': 'Nisha', 'avatarUrl': ''},
        }).avatar,
        '',
      );
      expect(
        ChatPreview.fromJson({
          'id': 'c1',
          'other': {'id': 'p1', 'name': 'Nisha'},
        }).avatar,
        '',
      );
    });
  });
}
