import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/data/repositories/diamond_repository.dart';
import 'package:mitra_user_app/features/video_call/view/diamonds_ran_out_dialog.dart';

class _Api extends Fake implements ApiService {
  final List<String> paths = [];

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    paths.add(path);
    return const ApiResponse(
      statusCode: 200,
      data: {
        'packages': [
          {
            'id': 'starter',
            'diamonds': 100,
            'label': 'Starter',
            'priceInr': 49,
          },
        ],
      },
    );
  }
}

void main() {
  const dialog = ValueKey('diamonds-ran-out-dialog');
  const purchase = ValueKey('call-limit-dialog');

  Future<_Api> open(
    WidgetTester tester, {
    Size size = const Size(1080, 2340),
    List<String>? events,
    bool? hasEnoughDiamonds,
  }) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final api = _Api();
    await tester.pumpWidget(
      RepositoryProvider(
        create: (_) => DiamondRepository(apiService: api),
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDiamondsRanOutDialog(
                context,
                hasEnoughDiamonds: hasEnoughDiamonds,
                onWatchAd: () => events?.add('watchAd'),
                onDismissed: () => events?.add('dismissed'),
                onSpendDiamonds: () => events?.add('spendDiamonds'),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('shows the dialog content', (tester) async {
    await open(tester);
    expect(find.byKey(dialog), findsOneWidget);
    expect(find.text('Your Diamonds Ran Out!'), findsOneWidget);
    expect(find.text('Buy Diamonds & Continue'), findsOneWidget);
    expect(find.text('Watch Ad to Continue'), findsOneWidget);
    expect(find.text('FREE'), findsOneWidget);
    expect(find.text('Talk Tomorrow'), findsOneWidget);
  });

  testWidgets('Buy Diamonds closes it and opens the purchase dialog', (
    tester,
  ) async {
    final api = await open(tester);
    await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-buy')));
    await tester.pumpAndSettle();
    expect(find.byKey(dialog), findsNothing);
    expect(find.byKey(purchase), findsOneWidget);
    expect(api.paths, ['/api/diamonds/packages']);
  });

  testWidgets('Watch Ad closes it and continues to the call (no ad yet)', (
    tester,
  ) async {
    final events = <String>[];
    final api = await open(tester, events: events);
    await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-ad')));
    await tester.pumpAndSettle();
    expect(find.byKey(dialog), findsNothing);
    expect(find.byKey(purchase), findsNothing);
    expect(events, ['watchAd']);
    expect(api.paths, isEmpty);
  });

  testWidgets('every other way out reports a dismissal', (tester) async {
    final events = <String>[];
    await open(tester, events: events);
    await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-buy')));
    await tester.pumpAndSettle();
    expect(events, ['dismissed']);

    await tester.tap(find.byKey(const ValueKey('call-limit-close')));
    await tester.pumpAndSettle();
    for (final key in ['diamonds-ran-out-later', 'diamonds-ran-out-close']) {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5)); // outside the dialog
    await tester.pumpAndSettle();
    expect(events, ['dismissed', 'dismissed', 'dismissed', 'dismissed']);
  });

  testWidgets('Talk Tomorrow and the close button close it', (tester) async {
    final api = await open(tester);
    await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-later')));
    await tester.pumpAndSettle();
    expect(find.byKey(dialog), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(dialog), findsNothing);
    expect(find.byKey(purchase), findsNothing);
    expect(api.paths, isEmpty);
  });

  testWidgets('fits a small phone without overflow', (tester) async {
    await open(tester, size: const Size(720, 1280)); // 274 x 488 dp
    expect(find.byKey(dialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('check-eligibility: hasEnoughDiamonds picks Spend or Buy Diamonds', () {
    // The title, subtitle, "Watch Reward Ad" and "Talk Tomorrow" are the
    // same dialog (same widget, same layout) in both cases; only the top
    // option's copy and the API's result differ.
    void expectSharedCopy() {
      expect(find.byKey(dialog), findsOneWidget);
      expect(find.text('Want to continue the call?'), findsOneWidget);
      expect(
        find.text(
          "Your call paused when your diamonds ran out. Choose how "
          "you'd like to continue.",
        ),
        findsOneWidget,
      );
      expect(find.text('Watch Reward Ad'), findsOneWidget);
      expect(
        find.text('Watch an ad & get 1 extra min of call.'),
        findsOneWidget,
      );
      expect(find.text('FREE'), findsOneWidget);
      expect(find.text('Talk Tomorrow'), findsOneWidget);
      expect(find.text('End this call and come back later.'), findsOneWidget);
    }

    testWidgets('hasEnoughDiamonds true: Spend Diamonds + Watch Reward Ad', (
      tester,
    ) async {
      final events = <String>[];
      await open(tester, events: events, hasEnoughDiamonds: true);
      expectSharedCopy();
      expect(find.text('Spend Diamonds & Continue'), findsOneWidget);
      expect(find.text('Resume your call using diamonds.'), findsOneWidget);
      // Not the "not enough diamonds" / original copy.
      expect(find.text('Buy Diamonds & Continue'), findsNothing);
      expect(find.text('Your Diamonds Ran Out!'), findsNothing);
      expect(find.byKey(const ValueKey('diamonds-ran-out-spend')), findsOneWidget);
      expect(find.byKey(const ValueKey('diamonds-ran-out-buy')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-spend')));
      await tester.pumpAndSettle();
      expect(find.byKey(dialog), findsNothing);
      expect(find.byKey(purchase), findsNothing, reason: 'no purchase dialog');
      expect(events, ['spendDiamonds']);
    });

    testWidgets(
      'hasEnoughDiamonds false: Purchase (Buy) Diamonds + Watch Reward Ad',
      (tester) async {
        final events = <String>[];
        final api = await open(tester, events: events, hasEnoughDiamonds: false);
        expectSharedCopy();
        expect(find.text('Buy Diamonds & Continue'), findsOneWidget);
        expect(
          find.text('Recharge to keep chatting without trouble.'),
          findsOneWidget,
        );
        expect(find.text('Spend Diamonds & Continue'), findsNothing);
        expect(
          find.byKey(const ValueKey('diamonds-ran-out-buy')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('diamonds-ran-out-spend')),
          findsNothing,
        );

        await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-buy')));
        await tester.pumpAndSettle();
        expect(find.byKey(dialog), findsNothing);
        // Same existing Diamond Purchase Dialog as every other caller.
        expect(find.byKey(purchase), findsOneWidget);
        expect(api.paths, ['/api/diamonds/packages']);
        expect(events, ['dismissed'], reason: 'buy also reports a dismissal');
      },
    );

    for (final answer in [true, false]) {
      testWidgets(
        'Watch Reward Ad works the same regardless of the answer '
        '(hasEnoughDiamonds: $answer)',
        (tester) async {
          final events = <String>[];
          final api = await open(
            tester,
            events: events,
            hasEnoughDiamonds: answer,
          );
          await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-ad')));
          await tester.pumpAndSettle();
          expect(find.byKey(dialog), findsNothing);
          expect(find.byKey(purchase), findsNothing);
          expect(events, ['watchAd']);
          expect(api.paths, isEmpty);
        },
      );

      testWidgets(
        'Talk Tomorrow and the close button still just dismiss '
        '(hasEnoughDiamonds: $answer)',
        (tester) async {
          final events = <String>[];
          await open(tester, events: events, hasEnoughDiamonds: answer);
          await tester.tap(
            find.byKey(const ValueKey('diamonds-ran-out-later')),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(dialog), findsNothing);
          expect(events, ['dismissed']);
        },
      );

      testWidgets(
        'fits a small phone without overflow (hasEnoughDiamonds: $answer)',
        (tester) async {
          await open(
            tester,
            size: const Size(720, 1280),
            hasEnoughDiamonds: answer,
          );
          expect(find.byKey(dialog), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
