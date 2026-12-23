import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/app.dart';
import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/network/socket_events.dart';
import 'package:mitra_partner_app/core/services/video_call_engine.dart';
import 'package:mitra_partner_app/data/models/call_models.dart';
import 'package:mitra_partner_app/data/repositories/call_repository.dart';
import 'package:mitra_partner_app/features/incoming_call/view/incoming_call_screen.dart';
import 'package:mitra_partner_app/features/video_call/view/video_call_screen.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_call_engine.dart';
import 'helpers/fake_socket.dart';

/// uid the server derives from the fake partner id '…a7b8c9d0'.
const _partnerUid = 0xa7b8c9d0;

Map<String, dynamic> _incoming([String callId = 'call-1']) => {
  'callId': callId,
  'channel': 'call_$callId',
  'caller': {'id': 'u1', 'name': 'Anjali', 'avatarUrl': null},
};

class _Call {
  _Call(this.deps, this.socket, this.engine, this.permissions);
  final AppDependencies deps;
  final FakeSocketTransport socket;
  final FakeVideoCallEngine engine;
  final FakeCallPermissions permissions;

  List<(String, Object)> emitted(String event) =>
      socket.emitted.where((e) => e.$1 == event).toList();
}

/// The whole app, signed in and on the home screen.
Future<_Call> _signedIn(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final socket = FakeSocketTransport();
  final engine = FakeVideoCallEngine();
  final permissions = FakeCallPermissions();
  final deps = await fakeDependencies(
    FakeApi(),
    socket: socket,
    callEngine: engine,
    callPermissions: permissions,
  );
  await tester.pumpWidget(
    MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
  );
  await tester.pumpAndSettle();
  expect(find.text(AppStrings.readyForToday), findsOneWidget);
  expect(socket.isConnected, isTrue);
  return _Call(deps, socket, engine, permissions);
}

Future<void> _ring(WidgetTester tester, _Call c, [String id = 'call-1']) async {
  c.socket.serverEmit(SocketEvents.callIncoming, _incoming(id));
  await _settle(tester);
}

Future<void> _accept(WidgetTester tester, _Call c) async {
  await tester.tap(find.byKey(const Key('call-accept')));
  await _settle(tester);
}

/// Lets navigation and async work finish. (pumpAndSettle never settles
/// while the ringing screen pulses, and would run past the ring timeout.)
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
  group('incoming call', () {
    testWidgets('call:incoming opens one ringing screen with the caller', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      expect(find.byType(IncomingCallScreen), findsOneWidget);
      expect(find.text('Anjali'), findsOneWidget);
      expect(find.text(AppStrings.incomingCall), findsOneWidget);

      // A repeated event (e.g. socket replay) doesn't stack a second screen.
      await _ring(tester, c);
      expect(find.byType(IncomingCallScreen), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('fits short or zoomed displays without overflowing', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      // About what the OnePlus 7 reported (384 × ~560 dp usable).
      tester.view.physicalSize = const Size(384, 560);
      await _ring(tester, c);
      expect(find.text('Anjali'), findsOneWidget);
      expect(find.byKey(const Key('call-accept')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Even shorter: it scrolls rather than overflowing.
      tester.view.physicalSize = const Size(384, 420);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      await _teardown(tester);
    });

    testWidgets('Decline sends call:respond accept=false and closes', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await tester.tap(find.byKey(const Key('call-decline')));
      await _settle(tester);
      expect(c.emitted(SocketEvents.callRespond).single.$2, {
        'callId': 'call-1',
        'accept': false,
      });
      expect(find.byType(IncomingCallScreen), findsNothing);
      expect(c.engine.joins, isEmpty);
      await _teardown(tester);
    });

    testWidgets('call:missed closes the ringing screen', (tester) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      c.socket.serverEmit(SocketEvents.callMissed, {'callId': 'call-1'});
      await _settle(tester);
      expect(find.byType(IncomingCallScreen), findsNothing);
      expect(find.text(AppStrings.callMissedFrom('Anjali')), findsOneWidget);
      expect(c.emitted(SocketEvents.callRespond), isEmpty);
      await _teardown(tester);
    });

    testWidgets('call:missed for another call is ignored', (tester) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      c.socket.serverEmit(SocketEvents.callMissed, {'callId': 'other'});
      await _settle(tester);
      expect(find.byType(IncomingCallScreen), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('without camera/mic access it keeps ringing and explains', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      c.permissions.granted = false;
      await _ring(tester, c);
      await _accept(tester, c);
      expect(c.permissions.requests, 1);
      expect(c.emitted(SocketEvents.callRespond), isEmpty);
      expect(find.byType(IncomingCallScreen), findsOneWidget);
      expect(find.text(AppStrings.callPermissionsNeeded), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('a late accept ("Call is not pending") shows the error', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      c.socket.onEmit = (event, data) => {'error': 'Call is not pending'};
      await _ring(tester, c);
      await _accept(tester, c);
      expect(find.byType(IncomingCallScreen), findsNothing);
      expect(find.byType(VideoCallScreen), findsNothing);
      expect(find.text('Call is not pending'), findsOneWidget);
      expect(c.engine.joins, isEmpty);
      await _teardown(tester);
    });
  });

  group('active call', () {
    testWidgets('Accept joins the Agora channel from the ack with our uid', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);

      expect(c.emitted(SocketEvents.callRespond).single.$2, {
        'callId': 'call-1',
        'accept': true,
      });
      expect(c.engine.joins.single, (
        'agora-token-call-1',
        'call_call-1',
        _partnerUid,
      ));
      expect(find.byType(VideoCallScreen), findsOneWidget);
      expect(find.byType(IncomingCallScreen), findsNothing);
      expect(find.byKey(const Key('local-video')), findsOneWidget);
      expect(find.text(AppStrings.callWaitingFor('Anjali')), findsOneWidget);

      // The caller's video arrives and the timer starts.
      c.engine.emit(const EngineRemoteJoined(42));
      await _settle(tester);
      expect(find.byKey(const Key('remote-video-42')), findsOneWidget);
      // 1s while settling + 3s more.
      await tester.pump(const Duration(seconds: 3));
      expect(find.textContaining('00:04'), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('Mute, Speaker and Flip drive the engine', (tester) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);

      await tester.tap(find.byKey(const Key('call-mute')));
      await tester.pump();
      expect(c.engine.micMuted, isTrue);
      expect(find.byIcon(Icons.mic_off_rounded), findsWidgets);
      await tester.tap(find.byKey(const Key('call-mute')));
      await tester.pump();
      expect(c.engine.micMuted, isFalse);

      await tester.tap(find.byKey(const Key('call-speaker')));
      await tester.pump();
      expect(c.engine.speakerOn, isFalse);

      await tester.tap(find.byKey(const Key('call-flip')));
      await tester.pump();
      expect(c.engine.cameraSwitches, 1);
      await _teardown(tester);
    });

    testWidgets('End sends call:end, leaves the channel and returns home', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);
      c.engine.emit(const EngineRemoteJoined(42));
      await tester.pump(const Duration(seconds: 5));

      await tester.tap(find.byKey(const Key('call-end')));
      await _settle(tester);
      expect(c.emitted(SocketEvents.callEnd).single.$2, {'callId': 'call-1'});
      expect(c.engine.inChannel, isFalse);
      expect(c.engine.leaveCount, 1);
      expect(find.byType(VideoCallScreen), findsNothing);
      expect(find.text(AppStrings.readyForToday), findsOneWidget);
      expect(find.text(AppStrings.callEndedAfter('00:05')), findsOneWidget);

      // The server's own call:ended afterwards changes nothing.
      c.socket.serverEmit(SocketEvents.callEnded, {
        'callId': 'call-1',
        'durationSeconds': 5,
        'reason': 'hangup',
      });
      await _settle(tester);
      expect(c.engine.leaveCount, 1);
      await _teardown(tester);
    });

    testWidgets('call:ended from the user closes the call with its duration', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);
      c.socket.serverEmit(SocketEvents.callEnded, {
        'callId': 'call-1',
        'durationSeconds': 75,
        'reason': 'hangup',
      });
      await _settle(tester);
      expect(find.byType(VideoCallScreen), findsNothing);
      expect(c.engine.inChannel, isFalse);
      expect(find.text(AppStrings.callEndedAfter('01:15')), findsOneWidget);
      // The partner didn't hang up, so no call:end is sent.
      expect(c.emitted(SocketEvents.callEnd), isEmpty);
      await _teardown(tester);
    });

    testWidgets('out_of_diamonds says why the call ended', (tester) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);
      c.socket.serverEmit(SocketEvents.callEnded, {
        'callId': 'call-1',
        'durationSeconds': 60,
        'reason': 'out_of_diamonds',
      });
      await _settle(tester);
      expect(find.text(AppStrings.callEndedOutOfDiamonds), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('a failed Agora join hangs up on the server', (tester) async {
      final c = await _signedIn(tester);
      c.engine.failJoin = true;
      await _ring(tester, c);
      await _accept(tester, c);
      expect(c.emitted(SocketEvents.callEnd).single.$2, {'callId': 'call-1'});
      expect(find.byType(VideoCallScreen), findsNothing);
      expect(find.text(CallRepository.callJoinFailedMessage), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('network drop shows reconnecting, then recovers', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);
      c.engine.emit(const EngineRemoteJoined(42));
      await _settle(tester);

      c.engine.emit(const EngineReconnecting());
      await _settle(tester);
      expect(find.textContaining(AppStrings.callReconnecting), findsOneWidget);
      c.engine.emit(const EngineReconnected());
      await _settle(tester);
      expect(find.textContaining(AppStrings.callReconnecting), findsNothing);
      expect(find.byType(VideoCallScreen), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('caller vanishing without call:ended ends the call', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);
      c.engine.emit(const EngineRemoteJoined(42));
      await _settle(tester);
      c.engine.emit(const EngineRemoteLeft(42, dropped: true));
      await _settle(tester);
      expect(find.textContaining(AppStrings.callReconnecting), findsWidgets);

      await tester.pump(const Duration(seconds: 9));
      await _settle(tester);
      expect(find.byType(VideoCallScreen), findsNothing);
      expect(c.emitted(SocketEvents.callEnd), hasLength(1));
      expect(find.text(AppStrings.callEndedConnectionLost), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets(
      'caller quitting Agora explicitly (dropped=false) ends the call quickly',
      (tester) async {
        final c = await _signedIn(tester);
        await _ring(tester, c);
        await _accept(tester, c);
        c.engine.emit(const EngineRemoteJoined(42));
        await _settle(tester);

        c.engine.emit(const EngineRemoteLeft(42, dropped: false));
        await tester.pump(const Duration(seconds: 1, milliseconds: 200));
        await _settle(tester);

        expect(find.byType(VideoCallScreen), findsNothing);
        expect(c.emitted(SocketEvents.callEnd), hasLength(1));
        await _teardown(tester);
      },
    );

    testWidgets('call:ended with nested call._id closes the active call', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);
      c.socket.serverEmit(SocketEvents.callEnded, {
        'call': {'_id': 'call-1'},
        'durationSeconds': 22,
        'reason': 'hangup',
      });
      await _settle(tester);
      expect(find.byType(VideoCallScreen), findsNothing);
      expect(c.engine.inChannel, isFalse);
      await _teardown(tester);
    });

    testWidgets(
      'call:ended (out_of_diamonds / without callId) closes open dialog AND VideoCallScreen',
      (tester) async {
        final c = await _signedIn(tester);
        await _ring(tester, c);
        await _accept(tester, c);
        c.engine.emit(const EngineRemoteJoined(42));
        await _settle(tester);

        // Open a dialog above VideoCallScreen (e.g. an alert/confirmation).
        final videoCtx = tester.element(find.byType(VideoCallScreen));
        showDialog<void>(
          context: videoCtx,
          builder: (_) => const AlertDialog(title: Text('Overlay popup')),
        );
        await _settle(tester);
        expect(find.text('Overlay popup'), findsOneWidget);
        expect(find.byType(VideoCallScreen), findsOneWidget);

        // Server emits call:ended (even without callId) -> must close BOTH.
        c.socket.serverEmit(SocketEvents.callEnded, {
          'durationSeconds': 185,
          'reason': 'out_of_diamonds',
        });
        await _settle(tester);

        expect(find.text('Overlay popup'), findsNothing);
        expect(find.byType(VideoCallScreen), findsNothing);
        expect(c.engine.inChannel, isFalse);
        expect(c.engine.leaveCount, 1);
        expect(find.text(AppStrings.callEndedOutOfDiamonds), findsOneWidget);
        await _teardown(tester);
      },
    );

    testWidgets('call:ended with reason max_duration closes the call', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);
      c.socket.serverEmit(SocketEvents.callEnded, {
        'callId': 'call-1',
        'durationSeconds': 300,
        'reason': 'max_duration',
      });
      await _settle(tester);

      expect(find.byType(VideoCallScreen), findsNothing);
      expect(c.engine.inChannel, isFalse);
      expect(find.text(AppStrings.callEndedAfter('05:00')), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('an engine failure (e.g. token expired) ends the call', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);
      c.engine.emit(const EngineFailed('The call session expired.'));
      await _settle(tester);
      expect(find.byType(VideoCallScreen), findsNothing);
      expect(c.engine.inChannel, isFalse);
      expect(find.text('The call session expired.'), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('another call:incoming during a call is ignored', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      await _ring(tester, c);
      await _accept(tester, c);
      await _ring(tester, c, 'call-2');
      expect(find.byType(IncomingCallScreen), findsNothing);
      expect(find.byType(VideoCallScreen), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('calls can follow each other without stacking listeners', (
      tester,
    ) async {
      final c = await _signedIn(tester);
      final listeners = c.socket.listenerCount(SocketEvents.callIncoming);
      expect(listeners, 1);
      for (var i = 1; i <= 3; i++) {
        await _ring(tester, c, 'call-$i');
        await _accept(tester, c);
        await tester.tap(find.byKey(const Key('call-end')));
        await _settle(tester);
        expect(find.byType(VideoCallScreen), findsNothing);
      }
      expect(c.engine.joins, hasLength(3));
      expect(c.engine.leaveCount, 3);
      expect(c.socket.listenerCount(SocketEvents.callIncoming), listeners);
      expect(c.socket.listenerCount(SocketEvents.callEnded), 1);
      await _teardown(tester);
    });

    testWidgets(
      'going to background (paused) ends an active call and leaves Agora',
      (tester) async {
        final c = await _signedIn(tester);
        await _ring(tester, c);
        await _accept(tester, c);
        c.engine.emit(const EngineRemoteJoined(42));
        await tester.pump(const Duration(seconds: 4));

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await _settle(tester);

        expect(c.engine.inChannel, isFalse);
        expect(c.emitted(SocketEvents.callEnd).single.$2, {'callId': 'call-1'});

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await _settle(tester);
        expect(find.byType(VideoCallScreen), findsNothing);
        await _teardown(tester);
      },
    );

    testWidgets(
      'app kill (detached) declines a ringing call and stops ringtone',
      (tester) async {
        final c = await _signedIn(tester);
        await _ring(tester, c);
        expect(find.byType(IncomingCallScreen), findsOneWidget);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.detached,
        );
        await _settle(tester);

        expect(c.emitted(SocketEvents.callRespond).single.$2, {
          'callId': 'call-1',
          'accept': false,
        });
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await _settle(tester);
        expect(find.byType(IncomingCallScreen), findsNothing);
        await _teardown(tester);
      },
    );
  });

  group('parsing', () {
    test('uid matches the server formula (last 8 hex digits of the id)', () {
      expect(CallRepository.uidFromId('665f1c2ab3e4d5f6a7b8c9d0'), 0xa7b8c9d0);
      expect(CallRepository.uidFromId('short'), isNull);
      expect(CallRepository.uidFromId('zzzzzzzzzzzz'), isNull);
    });

    test('call payloads follow the guide', () {
      final call = IncomingCall.tryParse({
        'callId': 'c9',
        'channel': 'ch',
        'caller': {
          'id': 'u1',
          'name': 'Anjali',
          'avatarUrl': 'https://x/a.jpg',
        },
      })!;
      expect(call.callId, 'c9');
      expect(call.channel, 'ch');
      expect(call.callerName, 'Anjali');
      expect(call.callerAvatarUrl, 'https://x/a.jpg');
      expect(IncomingCall.tryParse({'caller': {}}), isNull);

      final ended = EndedCall.tryParse({
        'callId': 'c9',
        'durationSeconds': 30,
        'reason': 'connection_lost',
      })!;
      expect(ended.reason, CallEndReason.connectionLost);
      expect(ended.durationSeconds, 30);
      expect(
        EndedCall.tryParse({'callId': 'c9', 'reason': 'weird'})!.reason,
        CallEndReason.unknown,
      );
    });
  });
}
