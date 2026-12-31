import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/features/recorded_call/recorded_call_scheduler.dart';
import 'package:mitra_user_app/features/recorded_call/view/incoming_recorded_call_screen.dart';

void main() {
  group('RecordedCallScheduler', () {
    late int calls;
    late RecordedCallScheduler scheduler;

    setUp(() {
      calls = 0;
      scheduler = RecordedCallScheduler(
        onDue: () {
          calls++;
          return true;
        },
      );
    });

    test('first call after 7 s, every later one 10 s after start()', () {
      fakeAsync((async) {
        scheduler.start();
        async.elapse(const Duration(seconds: 6));
        expect(calls, 0);
        async.elapse(const Duration(seconds: 1));
        expect(calls, 1);

        // Nothing until that call is over.
        async.elapse(const Duration(seconds: 60));
        expect(calls, 1);

        for (var n = 2; n <= 20; n++) {
          scheduler.start();
          async.elapse(const Duration(seconds: 9));
          expect(calls, n - 1);
          async.elapse(const Duration(seconds: 1));
          expect(calls, n);
        }
      });
    });

    test('cancel() pauses; start() counts the full delay again', () {
      fakeAsync((async) {
        scheduler
          ..start()
          ..start(); // ignored while it is counting
        async.elapse(const Duration(seconds: 5));
        scheduler.cancel();
        expect(scheduler.isRunning, isFalse);
        async.elapse(const Duration(seconds: 20));
        expect(calls, 0);

        scheduler.start();
        async.elapse(const Duration(seconds: 6));
        expect(calls, 0);
        async.elapse(const Duration(seconds: 1));
        expect(calls, 1);
      });
    });

    test('nobody free to call: tries again after the same delay', () {
      fakeAsync((async) {
        var free = false;
        var rang = 0;
        final scheduler = RecordedCallScheduler(
          onDue: () {
            if (free) rang++;
            return free;
          },
        )..start();
        async.elapse(const Duration(seconds: 13));
        expect(rang, 0);
        free = true;
        async.elapse(const Duration(seconds: 1));
        expect(rang, 1);
        scheduler.dispose();
      });
    });

    test('dispose() ends it for good', () {
      fakeAsync((async) {
        scheduler
          ..start()
          ..dispose()
          ..start();
        async.elapse(const Duration(seconds: 60));
        expect(calls, 0);
      });
    });
  });

  group('IncomingRecordedCallScreen', () {
    const partner = ProfileModel(
      id: 'p1',
      name: 'Meera',
      age: 24,
      bio: 'Love music and late night talks',
      languages: ['English', 'Hindi'],
      isOnline: true,
      callDiamonds: 90,
      callMinutes: 1,
    );

    testWidgets('renders partner info, languages, bio, price, and prevents double taps', (
      tester,
    ) async {
      var accepts = 0;
      var declines = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: IncomingRecordedCallScreen(
            profile: partner,
            onAccept: () => accepts++,
            onDecline: () => declines++,
          ),
        ),
      );

      expect(find.text('Meera, 24'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Hindi'), findsOneWidget);
      expect(find.text('Love music and late night talks'), findsOneWidget);
      expect(find.text('Incoming call'), findsOneWidget);
      expect(find.text('Recorded video - not live'), findsNothing);
      expect(find.text('Incoming recorded video call'), findsNothing);
      expect(find.text('90 diamonds for 1 min'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('recorded-call-accept')));
      await tester.tap(find.byKey(const ValueKey('recorded-call-accept')));
      await tester.tap(find.byKey(const ValueKey('recorded-call-decline')));
      expect(accepts, 1);
      expect(declines, 0);
    });

    testWidgets('auto-declines after ringTimeout (15s)', (tester) async {
      var declines = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: IncomingRecordedCallScreen(
            profile: partner,
            onAccept: () {},
            onDecline: () => declines++,
          ),
        ),
      );

      expect(find.text('Video message daily'), findsOneWidget);
      await tester.pump(const Duration(seconds: 14));
      expect(declines, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(declines, 1);
    });

    testWidgets('accept cancels 15s ringTimeout so no late decline fires', (
      tester,
    ) async {
      var accepts = 0;
      var declines = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: IncomingRecordedCallScreen(
            profile: partner,
            onAccept: () => accepts++,
            onDecline: () => declines++,
          ),
        ),
      );

      await tester.pump(const Duration(seconds: 5));
      await tester.tap(find.byKey(const ValueKey('recorded-call-accept')));
      await tester.pump(const Duration(seconds: 15));
      expect(accepts, 1);
      expect(declines, 0);
    });
  });
}
