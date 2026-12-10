import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/app.dart';
import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/network/socket_events.dart';
import 'package:mitra_partner_app/features/outgoing_call/view/outgoing_call_screen.dart';
import 'package:mitra_partner_app/features/users/view/users_screen.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_call_engine.dart';
import 'helpers/fake_socket.dart';

class _Call {
  _Call(this.deps, this.socket, this.engine);
  final AppDependencies deps;
  final FakeSocketTransport socket;
  final FakeVideoCallEngine engine;
}

/// The whole app, signed in, on Home, with the Users tab open.
Future<_Call> _onUsersTab(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final socket = FakeSocketTransport();
  final engine = FakeVideoCallEngine();
  final deps = await fakeDependencies(
    FakeApi(),
    socket: socket,
    callEngine: engine,
    callPermissions: FakeCallPermissions(),
  );
  await tester.pumpWidget(
    MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
  );
  await tester.pumpAndSettle();
  expect(find.text(AppStrings.readyForToday), findsOneWidget);

  await tester.tap(find.byIcon(Icons.videocam_outlined));
  await _settle(tester);
  expect(find.byType(UsersScreen), findsOneWidget);
  return _Call(deps, socket, engine);
}

/// Starts a call to the first user shown on the Users tab.
Future<void> _callFirstUser(WidgetTester tester) async {
  final icon = find
      .descendant(
        of: find.byType(UsersScreen),
        matching: find.byIcon(Icons.videocam_rounded),
      )
      .first;
  await tester.tap(icon);
  await _settle(tester);
  expect(find.byType(OutgoingCallScreen), findsOneWidget);
}

/// Lets navigation and async work finish without running past timers that
/// matter to the test (pumpAndSettle never settles while a call is
/// ringing, since the avatar keeps pulsing).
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
  group('outgoing call', () {
    testWidgets(
      'an unanswered call ends, closes the call screen and returns to '
      'the Users tab',
      (tester) async {
        await _onUsersTab(tester);
        await _callFirstUser(tester);

        // Ring timeout (10s) + grace (1s) + a little more.
        await tester.pump(const Duration(seconds: 12));
        await _settle(tester);

        expect(tester.takeException(), isNull);
        expect(find.byType(OutgoingCallScreen), findsNothing);
        expect(find.byType(UsersScreen), findsOneWidget);
        // The caller stays on the Users tab and is told the user is busy.
        expect(find.text(AppStrings.userBusyTitle), findsOneWidget);
        await tester.tap(find.text(AppStrings.userBusyAction));
        await _settle(tester);
        expect(find.text(AppStrings.userBusyTitle), findsNothing);
        expect(find.byType(UsersScreen), findsOneWidget);
        await _teardown(tester);
      },
    );

    testWidgets(
      'hanging up while ringing closes the call screen and returns to '
      'the Users tab',
      (tester) async {
        await _onUsersTab(tester);
        await _callFirstUser(tester);

        await tester.tap(find.byKey(const Key('outgoing-call-cancel')));
        await _settle(tester);

        expect(tester.takeException(), isNull);
        expect(find.byType(OutgoingCallScreen), findsNothing);
        expect(find.byType(UsersScreen), findsOneWidget);
        await _teardown(tester);
      },
    );

    testWidgets(
      'a stale call:declined arriving after the ring already timed out '
      'does not pop a second time',
      (tester) async {
        final c = await _onUsersTab(tester);
        await _callFirstUser(tester);

        // Ring timeout (10s) + grace (1s): the call ends locally and
        // Navigator.pop() is called, but the route's pop transition (and
        // the bloc/subscriptions it disposes) hasn't finished yet.
        await tester.pump(const Duration(seconds: 11, milliseconds: 100));

        // A decline from the user that crosses on the wire right then must
        // not be acted on a second time while the screen is still closing.
        c.socket.serverEmit(SocketEvents.callDeclined, {'callId': 'call-u1'});
        await _settle(tester);

        expect(tester.takeException(), isNull);
        expect(find.byType(UsersScreen), findsOneWidget);
        await _teardown(tester);
      },
    );
  });
}
