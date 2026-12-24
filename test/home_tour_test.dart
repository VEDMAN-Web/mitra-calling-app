import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mitra_partner_app/app.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_socket.dart';

Future<void> _teardown(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(hours: 2));
}

void main() {
  group('Home spotlight tour', () {
    testWidgets('shows on first open, steps through all tooltips, and persists', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = FakeApi();
      final deps = await fakeDependencies(
        api,
        socket: FakeSocketTransport(),
        homeTourSeen: false,
      );
      addTearDown(deps.socket.dispose);

      await tester.pumpWidget(
        MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
      );
      await tester.pumpAndSettle();

      // Overlay starts on the Go Online toggle.
      expect(find.byKey(const Key('spotlight-tour-overlay')), findsOneWidget);
      expect(find.text(AppStrings.tourOnlineTitle), findsOneWidget);
      expect(find.text('1 / 5'), findsOneWidget);

      // Next -> Gift bonus.
      await tester.tap(find.byKey(const Key('tour-next')));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.tourGiftTitle), findsOneWidget);
      expect(find.text('2 / 5'), findsOneWidget);

      // Back -> Go Online toggle.
      await tester.tap(find.byKey(const Key('tour-back')));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.tourOnlineTitle), findsOneWidget);

      // Step forward through remaining tooltips to finish.
      await tester.tap(find.byKey(const Key('tour-next')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tour-next')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('spotlight-tour-overlay')),
          matching: find.text(AppStrings.tourUsersTitle),
        ),
        findsOneWidget,
      );
      expect(find.text('3 / 5'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tour-next')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('spotlight-tour-overlay')),
          matching: find.text(AppStrings.tourChatsTitle),
        ),
        findsOneWidget,
      );
      expect(find.text('4 / 5'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tour-next')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('spotlight-tour-overlay')),
          matching: find.text(AppStrings.tourProfileTitle),
        ),
        findsOneWidget,
      );
      expect(find.text('5 / 5'), findsOneWidget);
      expect(find.text(AppStrings.tourDone), findsOneWidget);
      expect(find.byKey(const Key('tour-skip')), findsNothing);

      // Finish dismisses the overlay and persists per-partner seen flag.
      await tester.tap(find.byKey(const Key('tour-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('spotlight-tour-overlay')), findsNothing);
      expect(deps.auth.hasSeenHomeTour('${api.partner['_id']}'), isTrue);

      await _teardown(tester);
    });

    testWidgets('skip dismisses immediately and remembers dismissal', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = FakeApi();
      final deps = await fakeDependencies(
        api,
        socket: FakeSocketTransport(),
        homeTourSeen: false,
      );
      addTearDown(deps.socket.dispose);

      await tester.pumpWidget(
        MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('spotlight-tour-overlay')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tour-skip')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('spotlight-tour-overlay')), findsNothing);
      expect(deps.auth.hasSeenHomeTour('${api.partner['_id']}'), isTrue);

      await _teardown(tester);
    });

    testWidgets('does not show again when already seen', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final deps = await fakeDependencies(
        FakeApi(),
        socket: FakeSocketTransport(),
        homeTourSeen: true,
      );
      addTearDown(deps.socket.dispose);

      await tester.pumpWidget(
        MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('spotlight-tour-overlay')), findsNothing);
      await _teardown(tester);
    });

    testWidgets('renders without overflow on small 320x568 phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final deps = await fakeDependencies(
        FakeApi(),
        socket: FakeSocketTransport(),
        homeTourSeen: false,
      );
      addTearDown(deps.socket.dispose);

      await tester.pumpWidget(
        MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
      );
      await tester.pumpAndSettle();

      for (var i = 0; i < 5; i++) {
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('tour-next')));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const Key('spotlight-tour-overlay')), findsNothing);
      expect(tester.takeException(), isNull);

      await _teardown(tester);
    });
  });
}
