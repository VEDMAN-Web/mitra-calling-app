import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/notifications/onesignal_push_service.dart';

void main() {
  final service = OneSignalPushService.instance;

  setUp(() {
    service.resetDedupForTesting();
  });

  group('OneSignalPushService deduplication', () {
    test('drops duplicate with same messageId from socket and OneSignal', () {
      final t0 = DateTime(2026, 12, 24, 14, 30, 0);
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-1',
          body: 'Hi there!',
          messageId: 'msg-1',
          now: t0,
        ),
        isTrue,
      );
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-1',
          body: 'Hi there!',
          messageId: 'msg-1',
          now: t0.add(const Duration(seconds: 3)),
        ),
        isFalse,
      );
    });

    test('drops duplicate by conversationId + normalized body without messageId', () {
      final t0 = DateTime(2026, 12, 24, 14, 30, 0);
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-1',
          body: 'Hey! How are you?',
          now: t0,
        ),
        isTrue,
      );
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-1',
          body: '  hey!  how are you? ',
          now: t0.add(const Duration(seconds: 2)),
        ),
        isFalse,
      );
      // Same text after 15s TTL is allowed again.
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-1',
          body: 'Hey! How are you?',
          now: t0.add(const Duration(seconds: 16)),
        ),
        isTrue,
      );
    });

    test('allows same text in different conversations', () {
      final t0 = DateTime(2026, 12, 24, 14, 30, 0);
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-1',
          body: '📷 Photo',
          now: t0,
        ),
        isTrue,
      );
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-2',
          body: '📷 Photo',
          now: t0.add(const Duration(seconds: 1)),
        ),
        isTrue,
      );
    });

    test('suppresses notification for currently open conversation', () {
      service.setActiveConversation('conv-open');
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-open',
          body: 'Hello',
          messageId: 'msg-99',
        ),
        isFalse,
      );
      service.clearActiveConversation('conv-open');
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-open',
          body: 'Hello',
          messageId: 'msg-99',
        ),
        isTrue,
      );
    });

    test('allows distinct messages in the same conversation', () {
      final t0 = DateTime(2026, 12, 24, 14, 30, 0);
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-1',
          body: 'First',
          messageId: 'm1',
          now: t0,
        ),
        isTrue,
      );
      expect(
        service.shouldDisplayMessageNotification(
          conversationId: 'conv-1',
          body: 'Second',
          messageId: 'm2',
          now: t0.add(const Duration(seconds: 1)),
        ),
        isTrue,
      );
    });
  });
}
