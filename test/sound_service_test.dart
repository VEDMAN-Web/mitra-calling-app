import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/app.dart';
import 'package:mitra_partner_app/core/network/socket_events.dart';
import 'package:mitra_partner_app/features/incoming_call/view/incoming_call_screen.dart';
import 'package:mitra_partner_app/features/video_call/view/video_call_screen.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_call_engine.dart';
import 'helpers/fake_socket.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _teardown(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(hours: 2));
}

void main() {
  group('Incoming call ringtone', () {
    testWidgets('starts ringing on call:incoming and stops on Accept', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final socket = FakeSocketTransport();
      final sound = FakeSoundService();
      final deps = await fakeDependencies(
        FakeApi(),
        socket: socket,
        callEngine: FakeVideoCallEngine(),
        callPermissions: FakeCallPermissions(),
        sound: sound,
      );
      await tester.pumpWidget(
        MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
      );
      await tester.pumpAndSettle();

      socket.serverEmit(SocketEvents.callIncoming, {
        'callId': 'call-1',
        'channel': 'call_call-1',
        'caller': {'id': 'u1', 'name': 'Anjali'},
      });
      await _settle(tester);

      expect(find.byType(IncomingCallScreen), findsOneWidget);
      expect(sound.startRingtoneCalls, 1);
      expect(sound.isRinging, isTrue);

      await tester.tap(find.byKey(const Key('call-accept')));
      await _settle(tester);

      expect(find.byType(VideoCallScreen), findsOneWidget);
      expect(sound.isRinging, isFalse);
      expect(sound.stopRingtoneCalls, greaterThanOrEqualTo(1));

      await tester.tap(find.byKey(const Key('call-end')));
      await _settle(tester);
      await _teardown(tester);
    });

    testWidgets('stops ringing on Decline and on call:missed', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final socket = FakeSocketTransport();
      final sound = FakeSoundService();
      final deps = await fakeDependencies(
        FakeApi(),
        socket: socket,
        callEngine: FakeVideoCallEngine(),
        callPermissions: FakeCallPermissions(),
        sound: sound,
      );
      await tester.pumpWidget(
        MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
      );
      await tester.pumpAndSettle();

      // Call 1: Decline stops ringtone.
      socket.serverEmit(SocketEvents.callIncoming, {
        'callId': 'call-1',
        'channel': 'call_call-1',
        'caller': {'id': 'u1', 'name': 'Anjali'},
      });
      await _settle(tester);
      expect(sound.isRinging, isTrue);

      await tester.tap(find.byKey(const Key('call-decline')));
      await _settle(tester);
      expect(sound.isRinging, isFalse);

      // Call 2: Missed stops ringtone.
      socket.serverEmit(SocketEvents.callIncoming, {
        'callId': 'call-2',
        'channel': 'call_call-2',
        'caller': {'id': 'u1', 'name': 'Anjali'},
      });
      await _settle(tester);
      expect(sound.startRingtoneCalls, 2);
      expect(sound.isRinging, isTrue);

      socket.serverEmit(SocketEvents.callMissed, {'callId': 'call-2'});
      await _settle(tester);
      expect(sound.isRinging, isFalse);
      await _teardown(tester);
    });
  });

  group('Message & notification tones', () {
    testWidgets(
      'plays tone on incoming user message and notification:new, skips own messages and open conversation',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final socket = FakeSocketTransport();
        final sound = FakeSoundService();
        final deps = await fakeDependencies(
          FakeApi(),
          socket: socket,
          callEngine: FakeVideoCallEngine(),
          callPermissions: FakeCallPermissions(),
          sound: sound,
        );
        await tester.pumpWidget(
          MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
        );
        await tester.pumpAndSettle();

        // 1. Incoming text message from user when chat is closed -> plays tone.
        socket.serverEmit(SocketEvents.messageNew, {
          'conversationId': 'c1',
          'message': {
            '_id': 'm-user-1',
            'conversationId': 'c1',
            'senderRole': 'user',
            'type': 'text',
            'text': 'Hello!',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          },
        });
        await _settle(tester);
        expect(sound.notificationToneCalls, 1);

        // 2. Partner's own message echo -> does NOT play tone.
        socket.serverEmit(SocketEvents.messageNew, {
          'conversationId': 'c1',
          'message': {
            '_id': 'm-partner-1',
            'conversationId': 'c1',
            'senderRole': 'partner',
            'type': 'text',
            'text': 'Hi!',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          },
        });
        await _settle(tester);
        expect(sound.notificationToneCalls, 1);

        // 3. Message arriving for currently open conversation -> does NOT play.
        deps.chats.openConversationId = 'c1';
        socket.serverEmit(SocketEvents.messageNew, {
          'conversationId': 'c1',
          'message': {
            '_id': 'm-user-2',
            'conversationId': 'c1',
            'senderRole': 'user',
            'type': 'text',
            'text': 'In open chat',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          },
        });
        await _settle(tester);
        expect(sound.notificationToneCalls, 1);

        // 4. Message for a different (brand new) conversation -> plays tone.
        socket.serverEmit(SocketEvents.messageNew, {
          'conversationId': 'c99',
          'message': {
            '_id': 'm-user-3',
            'conversationId': 'c99',
            'senderRole': 'user',
            'type': 'text',
            'text': 'New user message',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          },
        });
        await _settle(tester);
        expect(sound.notificationToneCalls, 2);

        // 5. Non-gift alert via notification:new -> plays tone.
        socket.serverEmit(SocketEvents.notificationNew, {
          'type': 'chat_message',
          'title': 'New message',
          'message': 'Rahul sent a photo',
        });
        await _settle(tester);
        expect(sound.notificationToneCalls, 3);

        await _teardown(tester);
      },
    );
  });
}
