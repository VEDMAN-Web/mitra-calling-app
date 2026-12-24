import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/network/api_config.dart';
import 'package:mitra_partner_app/core/notifications/push_notification_service.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/core/theme/app_theme.dart';
import 'package:mitra_partner_app/data/models/chat_models.dart';
import 'package:mitra_partner_app/features/home/view/home_screen.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_socket.dart';

class _FakePushClient implements PushNotificationClient {
  final List<String> initializedAppIds = [];
  final List<String> loggedInIds = [];
  int permissionRequests = 0;
  int logoutCalls = 0;
  void Function(ChatPushTap tap)? clickListener;

  @override
  void initialize(String appId) => initializedAppIds.add(appId);

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return true;
  }

  @override
  void login(String externalId) => loggedInIds.add(externalId);

  @override
  void logout() => logoutCalls++;

  @override
  void addClickListener(void Function(ChatPushTap tap) onTap) {
    clickListener = onTap;
  }
}

void main() {
  tearDown(() => PushNotificationService.resetInstanceForTest());

  group('ApiConfig.oneSignalAppId', () {
    test('uses the configured partner OneSignal App ID', () {
      expect(
        ApiConfig.oneSignalAppId,
        'c7f660ff-d530-4af7-a5dd-715c3e4d95f0',
      );
    });
  });

  group('PushNotificationService.parseChatPushTap', () {
    test('parses valid message payload with sender title', () {
      final tap = PushNotificationService.parseChatPushTap(
        {'type': 'message', 'conversationId': 'conv-123'},
        title: 'Rahul',
      );
      expect(
        tap,
        const ChatPushTap(conversationId: 'conv-123', senderName: 'Rahul'),
      );
    });

    test('drops generic fallback title', () {
      final tap = PushNotificationService.parseChatPushTap(
        {'type': 'message', 'conversationId': ' conv-456 '},
        title: 'New message',
      );
      expect(tap, const ChatPushTap(conversationId: 'conv-456'));
    });

    test('ignores non-message or missing conversationId payloads', () {
      expect(
        PushNotificationService.parseChatPushTap(
          {'type': 'call', 'conversationId': 'conv-1'},
          title: 'Rahul',
        ),
        isNull,
      );
      expect(
        PushNotificationService.parseChatPushTap({'type': 'message'}),
        isNull,
      );
      expect(
        PushNotificationService.parseChatPushTap(
          {'type': 'message', 'conversationId': '   '},
        ),
        isNull,
      );
      expect(PushNotificationService.parseChatPushTap(null), isNull);
    });
  });

  group('PushNotificationService lifecycle', () {
    test('initializes once, requests permission, logs in and out', () async {
      final fake = _FakePushClient();
      final service = PushNotificationService(
        client: fake,
        isSupportedPlatformOverride: true,
      );

      // Before init, login/logout are safe no-ops.
      service.login('partner-1');
      service.logout();
      expect(fake.loggedInIds, isEmpty);
      expect(fake.logoutCalls, 0);

      await service.init();
      await service.init(); // idempotent
      await Future<void>.delayed(Duration.zero);

      expect(fake.initializedAppIds, ['c7f660ff-d530-4af7-a5dd-715c3e4d95f0']);
      expect(fake.permissionRequests, 1);
      expect(fake.clickListener, isNotNull);

      service.login('partner-1');
      service.login('partner-1'); // deduped within same session
      service.login('   '); // empty ignored
      expect(fake.loggedInIds, ['partner-1']);

      // Simulate cold-start tap before logout.
      fake.clickListener!(
        const ChatPushTap(conversationId: 'c-99', senderName: 'Amit'),
      );
      expect(
        service.pendingChatTap,
        const ChatPushTap(conversationId: 'c-99', senderName: 'Amit'),
      );

      // Logout clears pending tap and lets next login re-register same id.
      service.logout();
      expect(fake.logoutCalls, 1);
      expect(service.pendingChatTap, isNull);

      service.login('partner-1');
      expect(fake.loggedInIds, ['partner-1', 'partner-1']);
    });

    test('AuthRepository wires login and logout to PushNotificationService',
        () async {
      final fake = _FakePushClient();
      final service = PushNotificationService(
        client: fake,
        isSupportedPlatformOverride: true,
      );
      await service.init(promptPermission: false);
      PushNotificationService.resetInstanceForTest(service);

      final deps = await fakeDependencies(FakeApi());
      addTearDown(deps.socket.dispose);

      await deps.auth.verifyEmailOtp('partner@example.com', '123456');
      expect(fake.loggedInIds, [deps.auth.cachedPartner!.id]);

      await deps.auth.logout();
      expect(fake.logoutCalls, 1);
    });
  });

  group('HomeScreen chat push tap navigation', () {
    Widget buildApp(AppDependencies deps) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: deps.auth),
        RepositoryProvider.value(value: deps.partners),
        RepositoryProvider.value(value: deps.chats),
        RepositoryProvider.value(value: deps.wallet),
        RepositoryProvider.value(value: deps.mediaPicker),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const HomeScreen(),
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    );

    testWidgets('opens ChatDetailsScreen for pending cold-start chat tap', (
      tester,
    ) async {
      final fake = _FakePushClient();
      final service = PushNotificationService(
        client: fake,
        isSupportedPlatformOverride: true,
      );
      await service.init(promptPermission: false);
      PushNotificationService.resetInstanceForTest(service);

      final deps = await fakeDependencies(
        FakeApi(),
        socket: FakeSocketTransport(),
      );
      addTearDown(deps.socket.dispose);

      service.simulateChatTap(
        const ChatPushTap(conversationId: 'c1', senderName: 'Rahul'),
      );

      await tester.pumpWidget(buildApp(deps));
      await tester.pumpAndSettle();

      expect(service.pendingChatTap, isNull);
      expect(find.text('Rahul'), findsWidgets);
      expect(deps.chats.openConversationId, 'c1');
    });

    testWidgets('opens ChatDetailsScreen on warm tap while HomeScreen is open', (
      tester,
    ) async {
      final fake = _FakePushClient();
      final service = PushNotificationService(
        client: fake,
        isSupportedPlatformOverride: true,
      );
      await service.init(promptPermission: false);
      PushNotificationService.resetInstanceForTest(service);

      final deps = await fakeDependencies(
        FakeApi(),
        socket: FakeSocketTransport(),
      );
      addTearDown(deps.socket.dispose);

      await tester.pumpWidget(buildApp(deps));
      await tester.pumpAndSettle();

      service.simulateChatTap(
        const ChatPushTap(conversationId: 'c2', senderName: 'Karan'),
      );
      await tester.pumpAndSettle();

      expect(deps.chats.openConversationId, 'c2');
      expect(find.text('Karan'), findsWidgets);
    });

    test('ChatRepository caches fetched previews for resolveChatPreview', () async {
      final deps = await fakeDependencies(FakeApi());
      addTearDown(deps.socket.dispose);

      final page = await deps.chats.fetchChats();
      final first = page.items.first;
      expect(deps.chats.resolveChatPreview(first.id), first);
      expect(
        deps.chats.resolveChatPreview('unknown-id', senderName: 'Priya'),
        const ChatPreview(
          id: 'unknown-id',
          name: 'Priya',
          lastMessage: '',
          time: '',
        ),
      );
      deps.chats.clearCache();
      expect(deps.chats.cachedChat(first.id), isNull);
    });
  });
}
