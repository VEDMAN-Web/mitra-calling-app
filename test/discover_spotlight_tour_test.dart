import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/features/discover/view/discover_spotlight_tour.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DiscoverSpotlightTour.resetForTesting();
  });

  tearDown(() {
    DiscoverSpotlightTour.dismiss();
  });

  testWidgets('shows 3 spotlight steps once and persists seen flag', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                top: 24,
                right: 16,
                child: SizedBox(
                  key: DiscoverSpotlightTour.diamondChipKey,
                  width: 90,
                  height: 36,
                ),
              ),
              Positioned(
                top: 240,
                right: 24,
                child: SizedBox(
                  key: DiscoverSpotlightTour.firstFavoriteButtonKey,
                  width: 32,
                  height: 32,
                ),
              ),
              Positioned(
                top: 380,
                right: 24,
                child: SizedBox(
                  key: DiscoverSpotlightTour.firstCallButtonKey,
                  width: 36,
                  height: 36,
                ),
              ),
              Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    await DiscoverSpotlightTour.onDiscoverLoaded(
                      context,
                      canShow: () => true,
                    );
                    if (!context.mounted) return;
                    await DiscoverSpotlightTour.onStartupPopupsFinished(
                      context,
                      canShow: () => true,
                    );
                  },
                  child: const Text('Start'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('discover-spotlight-overlay')),
      findsOneWidget,
    );
    expect(find.text('Diamond Balance'), findsOneWidget);
    expect(find.text('1/3'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('spotlight-next-button')));
    await tester.pumpAndSettle();
    expect(find.text('Start Video Call'), findsOneWidget);
    expect(find.text('2/3'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('spotlight-next-button')));
    await tester.pumpAndSettle();
    expect(find.text('Save Favorites'), findsOneWidget);
    expect(find.text('Got it'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('spotlight-next-button')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('discover-spotlight-overlay')),
      findsNothing,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(DiscoverSpotlightTour.prefsKey), isTrue);

    // Calling again must not reopen the tour.
    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('discover-spotlight-overlay')),
      findsNothing,
    );
  });

  testWidgets('Skip dismisses the spotlight tour immediately', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                top: 24,
                right: 16,
                child: SizedBox(
                  key: DiscoverSpotlightTour.diamondChipKey,
                  width: 90,
                  height: 36,
                ),
              ),
              Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    await DiscoverSpotlightTour.onDiscoverLoaded(
                      context,
                      canShow: () => true,
                    );
                    if (!context.mounted) return;
                    await DiscoverSpotlightTour.onStartupPopupsFinished(
                      context,
                      canShow: () => true,
                    );
                  },
                  child: const Text('Start'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('discover-spotlight-overlay')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('spotlight-skip-button')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('discover-spotlight-overlay')),
      findsNothing,
    );
  });
}
