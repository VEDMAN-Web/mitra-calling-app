import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/features/recorded_call/recorded_call_scheduler.dart';
import 'package:mitra_user_app/features/recorded_call/view/incoming_recorded_call_screen.dart';

void main() {
  group('RecordedCallScheduler', () {
    test('fires at 7s, then waits for explicit start() after decline at 15s and 20s, max 3', () {
      fakeAsync((async) {
        var calls = 0;
        var show = true;
        late RecordedCallScheduler scheduler;
        scheduler = RecordedCallScheduler(
          onDue: () {
            calls++;
            return show;
          },
        );

        scheduler.start();
        async.elapse(const Duration(seconds: 6));
        expect(calls, 0);

        async.elapse(const Duration(seconds: 1));
        expect(calls, 1);
        expect(scheduler.isRunning, isFalse);
        expect(scheduler.remainingCount, 2);

        // Next timer must NOT start until start() is called again (after decline/call end).
        async.elapse(const Duration(seconds: 30));
        expect(calls, 1);

        // User declines call #1 -> start() schedules call #2 after 15s.
        scheduler.start();
        async.elapse(const Duration(seconds: 14));
        expect(calls, 1);
        async.elapse(const Duration(seconds: 1));
        expect(calls, 2);
        expect(scheduler.remainingCount, 1);

        // User declines call #2 -> start() schedules call #3 after 20s.
        scheduler.start();
        async.elapse(const Duration(seconds: 19));
        expect(calls, 2);
        async.elapse(const Duration(seconds: 1));
        expect(calls, 3);
        expect(scheduler.hasPending, isFalse);
        expect(scheduler.remainingCount, 0);

        // No 4th call ever fires.
        scheduler.start();
        async.elapse(const Duration(seconds: 60));
        expect(calls, 3);
      });
    });

    test('cancel() pauses timer without advancing and duplicate start() is ignored', () {
      fakeAsync((async) {
        var calls = 0;
        final scheduler = RecordedCallScheduler(
          onDue: () {
            calls++;
            return true;
          },
        );

        scheduler.start();
        scheduler.start(); // duplicate start ignored
        async.elapse(const Duration(seconds: 5));
        expect(calls, 0);

        scheduler.cancel();
        async.elapse(const Duration(seconds: 20));
        expect(calls, 0);
        expect(scheduler.remainingCount, 3);

        // Resumes with full 7s delay for call #1.
        scheduler.start();
        async.elapse(const Duration(seconds: 6));
        expect(calls, 0);
        async.elapse(const Duration(seconds: 1));
        expect(calls, 1);
        expect(scheduler.remainingCount, 2);
      });
    });

    test('skipped onDue() (returns false) does not consume a call slot', () {
      fakeAsync((async) {
        var allow = false;
        var calls = 0;
        final scheduler = RecordedCallScheduler(
          onDue: () {
            if (!allow) return false;
            calls++;
            return true;
          },
        );

        scheduler.start();
        async.elapse(const Duration(seconds: 7));
        expect(calls, 0);
        expect(scheduler.remainingCount, 3);

        allow = true;
        scheduler.start();
        async.elapse(const Duration(seconds: 7));
        expect(calls, 1);
        expect(scheduler.remainingCount, 2);
      });
    });

    test('dispose() locks scheduler until reset() starts a fresh 3-call sequence', () {
      fakeAsync((async) {
        var calls = 0;
        final scheduler = RecordedCallScheduler(
          onDue: () {
            calls++;
            return true;
          },
        );

        scheduler.start();
        async.elapse(const Duration(seconds: 7));
        scheduler.start();
        async.elapse(const Duration(seconds: 15));
        scheduler.start();
        async.elapse(const Duration(seconds: 20));
        expect(calls, 3);
        expect(scheduler.hasPending, isFalse);

        scheduler.dispose();
        expect(scheduler.isDisposed, isTrue);
        scheduler.start();
        async.elapse(const Duration(seconds: 60));
        expect(calls, 3);

        scheduler.reset();
        expect(scheduler.isDisposed, isFalse);
        expect(scheduler.hasPending, isTrue);
        expect(scheduler.remainingCount, 3);
        scheduler.start();
        async.elapse(const Duration(seconds: 7));
        expect(calls, 4);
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

    testWidgets('auto-declines after ringTimeout (10s)', (tester) async {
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

      await tester.pump(const Duration(seconds: 9));
      expect(declines, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(declines, 1);
    });

    testWidgets('accept cancels 10s ringTimeout so no late decline fires', (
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
      await tester.pump(const Duration(seconds: 10));
      expect(accepts, 1);
      expect(declines, 0);
    });
  });
}
