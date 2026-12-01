import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/config/splash_duration.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/network/api_exception.dart';
import 'package:mitra_partner_app/core/network/socket_events.dart';
import 'package:mitra_partner_app/core/network/socket_service.dart';
import 'package:mitra_partner_app/core/network/socket_transport.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/core/theme/app_theme.dart';
import 'package:mitra_partner_app/data/models/chat_models.dart';
import 'package:mitra_partner_app/features/home/view/home_screen.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_socket.dart';

const _rahul = ChatPreview(
  id: 'c1',
  name: 'Rahul',
  lastMessage: 'Are you free for a video call?',
  time: '',
);

Widget _harness(
  AppDependencies deps,
  String route,
  Object? args,
) => MultiRepositoryProvider(
  providers: [
    RepositoryProvider.value(value: deps.auth),
    RepositoryProvider.value(value: deps.partners),
    RepositoryProvider.value(value: deps.chats),
    RepositoryProvider.value(value: deps.wallet),
    RepositoryProvider.value(value: deps.mediaPicker),
    RepositoryProvider.value(value: const SplashDuration(Duration(hours: 1))),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    onGenerateRoute: AppRouter.onGenerateRoute,
    onGenerateInitialRoutes: (_) => [
      AppRouter.onGenerateRoute(RouteSettings(name: route, arguments: args)),
    ],
  ),
);

Future<void> _teardown(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(hours: 2));
}

void _setSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Map<String, dynamic> _newMessage(
  String conversationId,
  String id,
  String text, {
  String senderRole = 'user',
}) => {
  'conversationId': conversationId,
  'message': FakeSocketTransport.savedMessage(
    id: id,
    conversationId: conversationId,
    text: text,
    senderRole: senderRole,
  ),
};

void main() {
  group('chat details over the socket', () {
    testWidgets('connects with the saved JWT and shows message:new live', (
      tester,
    ) async {
      _setSize(tester);
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();
      expect(socket.openedWith, ['test-token']);
      expect(socket.isConnected, isTrue);

      socket.serverEmit(
        SocketEvents.messageNew,
        _newMessage('c1', 'live1', 'Are you there?'),
      );
      // A message for another conversation must not show here.
      socket.serverEmit(
        SocketEvents.messageNew,
        _newMessage('c2', 'other1', 'Message for Karan'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Are you there?'), findsOneWidget);
      expect(find.text('Message for Karan'), findsNothing);
      await _teardown(tester);
    });

    testWidgets('sends message:send, shows the ack once and clears the draft', (
      tester,
    ) async {
      _setSize(tester);
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '  Hello Rahul  ');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();

      final (event, payload) = socket.emitted.single;
      expect(event, SocketEvents.messageSend);
      expect(payload, {'conversationId': 'c1', 'text': 'Hello Rahul'});
      expect(find.text('Hello Rahul'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );

      // The server also echoes the sent message to the partner's room.
      socket.serverEmit(
        SocketEvents.messageNew,
        _newMessage('c1', 'sent-1', 'Hello Rahul', senderRole: 'partner'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hello Rahul'), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('message:new before the ack still shows the message once', (
      tester,
    ) async {
      _setSize(tester);
      final socket = FakeSocketTransport();
      socket.onEmit = (event, data) {
        // Server broadcasts first, then acks.
        socket.serverEmit(
          SocketEvents.messageNew,
          _newMessage(
            'c1',
            'race1',
            data['text'] as String,
            senderRole: 'partner',
          ),
        );
        return {
          'message': FakeSocketTransport.savedMessage(
            id: 'race1',
            conversationId: 'c1',
            text: data['text'] as String,
          ),
        };
      };
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Quick reply');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Quick reply'), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('an error ack shows the error and keeps the draft', (
      tester,
    ) async {
      _setSize(tester);
      final socket = FakeSocketTransport()
        ..onEmit = (_, _) => {'error': 'Conversation not found'};
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Hello?');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Conversation not found'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Hello?',
      );
      await _teardown(tester);
    });

    testWidgets('sending while offline fails fast without emitting', (
      tester,
    ) async {
      _setSize(tester);
      final socket = FakeSocketTransport()..reachable = false;
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Hello?');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(socket.emitted, isEmpty);
      expect(find.text(SocketService.notConnectedMessage), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('after reconnecting, messages missed offline are loaded', (
      tester,
    ) async {
      _setSize(tester);
      final api = FakeApi();
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(api, socket: socket);
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();

      socket.drop();
      api.routes['GET /partners/chats/c1/messages'] = (_) => const FakeReply({
        'page': 1,
        'limit': 50,
        'messages': [
          {
            '_id': 'm1',
            'senderRole': 'user',
            'text': 'Hi 😊',
            'createdAt': '2026-11-22T16:54:00.000Z',
          },
          {
            '_id': 'missed',
            'senderRole': 'user',
            'text': 'Sent while you were offline',
            'createdAt': '2026-11-22T16:58:00.000Z',
          },
        ],
      });
      socket.restore();
      await tester.pumpAndSettle();
      expect(find.text('Sent while you were offline'), findsOneWidget);
      // Nothing already on screen is duplicated.
      expect(find.text('Hi 😊'), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('call logs from message:new read as calls', (tester) async {
      _setSize(tester);
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(_harness(deps, AppRoutes.chatDetails, _rahul));
      await tester.pumpAndSettle();
      socket.serverEmit(SocketEvents.messageNew, {
        'conversationId': 'c1',
        'message': {
          '_id': 'call-log',
          'conversationId': 'c1',
          'senderRole': 'user',
          'type': 'call',
          'call': {
            'status': 'missed',
            'callerRole': 'user',
            'durationSeconds': 0,
          },
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        },
      });
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.callLogMissed), findsOneWidget);
      await _teardown(tester);
    });
  });

  group('chat list over the socket', () {
    testWidgets('message:new updates the row, unread badge and order', (
      tester,
    ) async {
      _setSize(tester);
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(
        _harness(deps, AppRoutes.home, HomeTab.chats.index),
      );
      await tester.pumpAndSettle();
      expect(find.text('You free tonight?'), findsOneWidget);

      socket.serverEmit(
        SocketEvents.messageNew,
        _newMessage('c2', 'k1', 'Call me at 9'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Call me at 9'), findsOneWidget);
      expect(find.text('You free tonight?'), findsNothing);
      // Karan moved above Rahul.
      expect(
        tester.getTopLeft(find.text('Karan')).dy,
        lessThan(tester.getTopLeft(find.text('Rahul')).dy),
      );
      await _teardown(tester);
    });

    testWidgets('opening and closing chats never stacks listeners', (
      tester,
    ) async {
      _setSize(tester);
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(
        _harness(deps, AppRoutes.home, HomeTab.chats.index),
      );
      await tester.pumpAndSettle();
      final baseline = socket.listenerCount(SocketEvents.messageNew);
      expect(baseline, 1);

      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('Rahul'));
        await tester.pumpAndSettle();
        expect(socket.listenerCount(SocketEvents.messageNew), baseline + 1);
        await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
        await tester.pumpAndSettle();
        expect(socket.listenerCount(SocketEvents.messageNew), baseline);
      }
      // One connection for the whole session, still open.
      expect(socket.openedWith, hasLength(1));
      expect(socket.isConnected, isTrue);
      await _teardown(tester);
    });

    testWidgets('leaving the signed-in shell closes the socket', (
      tester,
    ) async {
      _setSize(tester);
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      await tester.pumpWidget(
        _harness(deps, AppRoutes.home, HomeTab.chats.index),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      expect(socket.isConnected, isFalse);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(socket.listenerCount(SocketEvents.messageNew), 0);
      await _teardown(tester);
    });
  });

  group('SocketService', () {
    Future<(SocketService, FakeSocketTransport)> service({
      Duration ackTimeout = const Duration(seconds: 15),
    }) async {
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(FakeApi(), socket: socket);
      return (
        SocketService(
          storage: deps.storage,
          transport: socket,
          ackTimeout: ackTimeout,
        ),
        socket,
      );
    }

    test('stays connected until the last holder releases it', () async {
      final (s, socket) = await service();
      s.acquire();
      s.acquire();
      expect(socket.openedWith, ['test-token']);
      s.release();
      expect(socket.isConnected, isTrue);
      s.release();
      expect(socket.isConnected, isFalse);
    });

    test('does not connect without a session', () async {
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(
        FakeApi(),
        token: null,
        socket: socket,
      );
      SocketService(storage: deps.storage, transport: socket).acquire();
      expect(socket.openedWith, isEmpty);
    });

    test('reconnected fires on reconnect, not on the first connect', () async {
      final (s, socket) = await service();
      var count = 0;
      s.reconnected.listen((_) => count++);
      s.acquire();
      await Future<void>.delayed(Duration.zero);
      expect(count, 0);
      socket.drop();
      socket.restore();
      await Future<void>.delayed(Duration.zero);
      expect(count, 1);
    });

    test('resume reconnects a dropped connection', () async {
      final (s, socket) = await service();
      s.acquire();
      socket
        ..drop()
        ..reachable = true;
      s.resume();
      expect(socket.isConnected, isTrue);
      expect(s.currentStatus, SocketStatus.connected);
    });

    test('an unanswered emit times out with a readable error', () async {
      final (s, socket) = await service(
        ackTimeout: const Duration(milliseconds: 20),
      );
      socket.onEmit = (_, _) => null;
      s.acquire();
      await expectLater(
        s.emitWithAck(SocketEvents.messageSend, {'conversationId': 'c1'}),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            SocketService.timeoutMessage,
          ),
        ),
      );
    });

    test('incoming payloads without a message are ignored', () {
      expect(IncomingChatMessage.tryParse({'conversationId': 'c1'}), isNull);
      expect(IncomingChatMessage.tryParse(null), isNull);
      final parsed = IncomingChatMessage.tryParse(_newMessage('c1', 'x', 'hi'));
      expect(parsed?.conversationId, 'c1');
      expect(parsed?.message.text, 'hi');
      expect(parsed?.message.isMine, isFalse);
    });
  });
}
