import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/app.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/network/socket_events.dart';
import 'package:mitra_partner_app/data/models/call_models.dart';
import 'package:mitra_partner_app/features/outgoing_call/view/outgoing_call_screen.dart';
import 'package:mitra_partner_app/features/users/view/users_screen.dart';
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

const _sampleEmojis = [
  {'id': 'e2', 'emoji': '😍', 'label': 'Heart Eyes', 'sortOrder': 2},
  {'id': 'e1', 'emoji': '❤️', 'label': 'Love', 'sortOrder': 1},
  {'id': 'e3', 'emoji': '🔥', 'label': 'Fire', 'sortOrder': 3},
];

void main() {
  group('REST & models', () {
    test('fetchCallEmojis parses and sorts by sortOrder and handles failures cleanly', () async {
      final api = FakeApi();
      api.routes['GET /partners/calls/emojis'] = (_) =>
          const FakeReply({'emojis': _sampleEmojis});
      final deps = await fakeDependencies(api);

      final list = await deps.calls.fetchCallEmojis();
      expect(list.map((e) => e.emoji), ['❤️', '😍', '🔥']);
      expect(list.first.id, 'e1');

      // Admin updates list -> forceRefresh reflects updated emojis immediately.
      api.routes['GET /partners/calls/emojis'] = (_) => const FakeReply({
        'emojis': [
          {'id': 'e4', 'emoji': '😂', 'label': 'Laugh', 'sortOrder': 1},
        ],
      });
      final updated = await deps.calls.fetchCallEmojis(forceRefresh: true);
      expect(updated.map((e) => e.emoji), ['😂']);

      // Server error falls back safely without crashing.
      api.routes['GET /partners/calls/emojis'] = (_) =>
          const FakeReply({'message': 'Down'}, status: 500);
      final cached = await deps.calls.fetchCallEmojis(forceRefresh: true);
      expect(cached.map((e) => e.emoji), ['😂']);
    });

    test('CallEmojiReaction parses incoming socket payloads', () {
      final reaction = CallEmojiReaction.tryParse({
        'callId': 'c1',
        'emojiId': 'e1',
        'emoji': '❤️',
        'label': 'Love',
        'senderRole': 'user',
        'senderId': 'u1',
        'sentAt': '2026-12-23T05:00:00.000Z',
      });
      expect(reaction, isNotNull);
      expect(reaction!.callId, 'c1');
      expect(reaction.emoji, '❤️');
      expect(reaction.senderRole, 'user');
      expect(reaction.isFromPartner('partner-1'), isFalse);
    });
  });

  group('Incoming VideoCallScreen emojis', () {
    testWidgets('hides React button when emojis list is empty', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(
        FakeApi(),
        socket: socket,
        callEngine: FakeVideoCallEngine(),
        callPermissions: FakeCallPermissions(),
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
      await tester.tap(find.byKey(const Key('call-accept')));
      await _settle(tester);

      expect(find.byType(VideoCallScreen), findsOneWidget);
      expect(find.byKey(const Key('call-react')), findsNothing);
      await _teardown(tester);
    });

    testWidgets(
      'partner sends emoji (deduped echo, 300ms throttle), receives user emoji, and ignores other callId',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final api = FakeApi();
        api.routes['GET /partners/calls/emojis'] = (_) =>
            const FakeReply({'emojis': _sampleEmojis});
        final socket = FakeSocketTransport();
        final deps = await fakeDependencies(
          api,
          socket: socket,
          callEngine: FakeVideoCallEngine(),
          callPermissions: FakeCallPermissions(),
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
        await tester.tap(find.byKey(const Key('call-accept')));
        await _settle(tester);

        socket.onEmit = (event, data) {
          if (event == SocketEvents.callEmoji) return {'ok': true};
          return null;
        };

        expect(find.byKey(const Key('call-react')), findsOneWidget);
        expect(find.text(AppStrings.react), findsOneWidget);

        // Open reaction bar and tap ❤️ once, then rapid-tap within 300ms.
        await tester.tap(find.byKey(const Key('call-react')));
        await tester.pump();
        expect(find.byKey(const Key('call-emoji-picker')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('call-emoji-❤️')));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.byKey(const ValueKey('call-emoji-😍')));
        await tester.pump(const Duration(milliseconds: 100));

        final sentEmojis = socket.emitted
            .where((e) => e.$1 == SocketEvents.callEmoji)
            .toList();
        expect(sentEmojis, hasLength(1));
        expect(sentEmojis.single.$2, {
          'callId': 'call-1',
          'emojiId': 'e1',
          'emoji': '❤️',
        });

        // One optimistic floating ❤️ particle (plus 1 in the open picker = 2).
        expect(find.text('❤️'), findsNWidgets(2));

        // Server echoes our own tap back -> must NOT duplicate floating ❤️.
        socket.serverEmit(SocketEvents.callEmoji, {
          'callId': 'call-1',
          'emojiId': 'e1',
          'emoji': '❤️',
          'senderRole': 'partner',
          'senderId': '665f1c2ab3e4d5f6a7b8c9d0',
        });
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('❤️'), findsNWidgets(2));

        // User sends 🔥 for another call -> ignored.
        socket.serverEmit(SocketEvents.callEmoji, {
          'callId': 'other-call',
          'emojiId': 'e3',
          'emoji': '🔥',
          'senderRole': 'user',
          'senderId': 'u1',
        });
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('🔥'), findsOneWidget); // Only in picker.

        // User sends 🔥 for active call -> floats onto screen!
        socket.serverEmit(SocketEvents.callEmoji, {
          'callId': 'call-1',
          'emojiId': 'e3',
          'emoji': '🔥',
          'senderRole': 'user',
          'senderId': 'u1',
        });
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('🔥'), findsNWidgets(2)); // Picker + floating bubble.

        // Floating layer does not block End button.
        await tester.tap(find.byKey(const Key('call-end')));
        await _settle(tester);
        expect(find.byType(VideoCallScreen), findsNothing);
        await _teardown(tester);
      },
    );
  });

  group('OutgoingCallScreen emojis', () {
    testWidgets('partner can send and receive emojis during outgoing video call', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = FakeApi();
      api.routes['GET /partners/calls/emojis'] = (_) =>
          const FakeReply({'emojis': _sampleEmojis});
      final socket = FakeSocketTransport();
      final deps = await fakeDependencies(
        api,
        socket: socket,
        callEngine: FakeVideoCallEngine(),
        callPermissions: FakeCallPermissions(),
      );
      await tester.pumpWidget(
        MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.videocam_outlined));
      await _settle(tester);
      final callIcon = find
          .descendant(
            of: find.byType(UsersScreen),
            matching: find.byIcon(Icons.videocam_rounded),
          )
          .first;
      await tester.tap(callIcon);
      await _settle(tester);

      socket.serverEmit(SocketEvents.callAccepted, {
        'callId': 'call-u1',
        'channel': 'call_u1',
      });
      await _settle(tester);
      expect(find.byType(OutgoingCallScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('outgoing-call-react')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('call-emoji-😍')));
      await tester.pump(const Duration(milliseconds: 50));

      final sent = socket.emitted
          .where((e) => e.$1 == SocketEvents.callEmoji)
          .single;
      expect(sent.$2, {
        'callId': 'call-u1',
        'emojiId': 'e2',
        'emoji': '😍',
      });

      // Remote user reacts with 🔥.
      socket.serverEmit(SocketEvents.callEmoji, {
        'callId': 'call-u1',
        'emojiId': 'e3',
        'emoji': '🔥',
        'senderRole': 'user',
        'senderId': 'u1',
      });
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('🔥'), findsNWidgets(2));

      // Sending after call ends ("Call is not ongoing") never crashes.
      socket.onEmit = (event, _) => event == SocketEvents.callEmoji
          ? {'error': 'Call is not ongoing'}
          : null;
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const Key('outgoing-call-end')));
      await _settle(tester);
      await _teardown(tester);
    });
  });
}
