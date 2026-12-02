import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/app.dart';
import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/network/socket_events.dart';
import 'package:mitra_partner_app/features/incoming_call/view/incoming_call_screen.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_socket.dart';

class _App {
  _App(this.api, this.socket, this.deps);
  final FakeApi api;
  final FakeSocketTransport socket;
  final AppDependencies deps;

  List<String> availabilityPosts() => [
    for (final r in api.requests)
      if (r.method == 'POST' && r.path == '/partners/availability')
        '${(r.data as Map)['isOnline']}',
  ];
}

Future<_App> _open(
  WidgetTester tester, {
  bool serverOnline = false,
  FakeApi? api,
  FakeSocketTransport? socket,
}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final fakeApi = api ?? FakeApi();
  fakeApi.isOnline = serverOnline;
  final fakeSocket = socket ?? FakeSocketTransport();
  final deps = await fakeDependencies(fakeApi, socket: fakeSocket);
  await tester.pumpWidget(
    MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
  );
  await tester.pumpAndSettle();
  return _App(fakeApi, fakeSocket, deps);
}

Future<void> _teardown(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(hours: 2));
}

void main() {
  group('availability', () {
    testWidgets('opening the app shows the status the server has', (
      tester,
    ) async {
      await _open(tester, serverOnline: true);
      expect(find.text(AppStrings.youAreOnline), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('offline → online posts isOnline=true and shows the reply', (
      tester,
    ) async {
      final app = await _open(tester);
      expect(find.text(AppStrings.youAreOffline), findsOneWidget);
      await tester.tap(find.text(AppStrings.youAreOffline));
      await tester.pumpAndSettle();
      expect(app.availabilityPosts(), ['true']);
      expect(find.text(AppStrings.youAreOnline), findsOneWidget);
      expect(find.text(AppStrings.nowOnline), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('online → offline posts isOnline=false and shows the reply', (
      tester,
    ) async {
      final app = await _open(tester, serverOnline: true);
      await tester.tap(find.text(AppStrings.youAreOnline));
      await tester.pumpAndSettle();
      expect(app.availabilityPosts(), ['false']);
      expect(find.text(AppStrings.youAreOffline), findsOneWidget);
      expect(find.text(AppStrings.nowOffline), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('the status only changes after the server answers', (
      tester,
    ) async {
      final api = FakeApi();
      final app = await _open(tester, api: api);
      api.responseDelay = const Duration(seconds: 2);
      await tester.tap(find.text(AppStrings.youAreOffline));
      await tester.pump(const Duration(milliseconds: 500));
      // Still waiting: still offline, with a spinner on the switch.
      expect(find.text(AppStrings.youAreOffline), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.youAreOnline), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(app.availabilityPosts(), ['true']);
      await _teardown(tester);
    });

    testWidgets('repeated taps while updating send one request', (
      tester,
    ) async {
      final api = FakeApi();
      final app = await _open(tester, api: api);
      api.responseDelay = const Duration(seconds: 2);
      for (var i = 0; i < 4; i++) {
        await tester.tap(
          find.text(AppStrings.youAreOffline),
          warnIfMissed: false,
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(app.availabilityPosts(), ['true']);
      expect(find.text(AppStrings.youAreOnline), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('a failed change keeps the real status and shows why', (
      tester,
    ) async {
      final api = FakeApi();
      api.routes['POST /partners/availability'] = (_) => const FakeReply({
        'message': 'Partner is not approved yet',
      }, status: 403);
      final app = await _open(tester, api: api);
      await tester.tap(find.text(AppStrings.youAreOffline));
      await tester.pumpAndSettle();
      expect(app.availabilityPosts(), ['true']);
      expect(find.text(AppStrings.youAreOffline), findsOneWidget);
      expect(find.text('Partner is not approved yet'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      // And the switch works again afterwards.
      api.routes['POST /partners/availability'] =
          FakeApi().routes['POST /partners/availability']!;
      await tester.tap(find.text(AppStrings.youAreOffline));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.youAreOnline), findsOneWidget);
      await _teardown(tester);
    });

    testWidgets('a network error does not flip the status', (tester) async {
      final api = FakeApi();
      api.routes['POST /partners/availability'] = (_) =>
          const FakeReply({'message': 'boom'}, status: 500);
      await _open(tester, api: api);
      await tester.tap(find.text(AppStrings.youAreOffline));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.youAreOffline), findsOneWidget);
      expect(find.text(AppStrings.youAreOnline), findsNothing);
      await _teardown(tester);
    });

    testWidgets('an expired token returns to login', (tester) async {
      final api = FakeApi();
      final app = await _open(tester, api: api);
      api.routes['POST /partners/availability'] = (_) =>
          const FakeReply({'message': 'Unauthorized'}, status: 401);
      await tester.tap(find.text(AppStrings.youAreOffline));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.loginTitle), findsOneWidget);
      expect(app.deps.storage.hasSession, isFalse);
      await _teardown(tester);
    });

    testWidgets('a reply without the status is checked with the server', (
      tester,
    ) async {
      final api = FakeApi();
      api.routes['POST /partners/availability'] = (r) {
        // The server applies it but the reply doesn't say.
        api.isOnline = (r.data as Map)['isOnline'] as bool;
        return const FakeReply({'message': 'ok'});
      };
      await _open(tester, api: api);
      final before = api.requests.where((r) => r.path == '/partners/dashboard');
      final dashboardLoads = before.length;
      await tester.tap(find.text(AppStrings.youAreOffline));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.youAreOnline), findsOneWidget);
      expect(
        api.requests.where((r) => r.path == '/partners/dashboard').length,
        dashboardLoads + 1,
      );
      await _teardown(tester);
    });

    testWidgets('the status survives tab changes and returns after reopening', (
      tester,
    ) async {
      final app = await _open(tester);
      await tester.tap(find.text(AppStrings.youAreOffline));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.youAreOnline), findsOneWidget);

      await tester.tap(find.text(AppStrings.navChats));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.navHome));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.youAreOnline), findsOneWidget);
      expect(app.availabilityPosts(), ['true']);

      // Closing and reopening reads it from the server again.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(hours: 2));
      final reopened = await _open(
        tester,
        api: app.api,
        serverOnline: app.api.isOnline,
      );
      expect(find.text(AppStrings.youAreOnline), findsOneWidget);
      expect(reopened.availabilityPosts(), ['true']);
      await _teardown(tester);
    });

    testWidgets('after a reconnect the status is re-read (auto-offline)', (
      tester,
    ) async {
      final api = FakeApi();
      final socket = FakeSocketTransport();
      await _open(tester, serverOnline: true, api: api, socket: socket);
      expect(find.text(AppStrings.youAreOnline), findsOneWidget);

      // Disconnected for too long: the server switched her offline.
      socket.drop();
      api.isOnline = false;
      socket.restore();
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.youAreOffline), findsOneWidget);
      await _teardown(tester);
    });
  });

  group('availability and calls', () {
    testWidgets('going online or offline never touches the call socket', (
      tester,
    ) async {
      final app = await _open(tester);
      await tester.tap(find.text(AppStrings.youAreOffline));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.youAreOnline));
      await tester.pumpAndSettle();
      expect(app.socket.emitted, isEmpty);
      await _teardown(tester);
    });

    testWidgets('an online partner still rings on call:incoming', (
      tester,
    ) async {
      final app = await _open(tester);
      await tester.tap(find.text(AppStrings.youAreOffline));
      await tester.pumpAndSettle();
      app.socket.serverEmit(SocketEvents.callIncoming, {
        'callId': 'c1',
        'channel': 'call_c1',
        'caller': {'id': 'u1', 'name': 'Anjali', 'avatarUrl': null},
      });
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(IncomingCallScreen), findsOneWidget);
      await _teardown(tester);
    });
  });
}
