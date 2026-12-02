import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/widgets/network_image_fallback.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets('no url: the default person-icon fallback (unchanged '
      'behaviour for every existing caller)', (tester) async {
    await pump(tester, const NetworkImageFallback(url: null));
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
  });

  testWidgets('empty url: the same default fallback', (tester) async {
    await pump(tester, const NetworkImageFallback(url: ''));
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
  });

  testWidgets('a bad host (fails to load): the default fallback', (
    tester,
  ) async {
    await pump(
      tester,
      const NetworkImageFallback(url: 'https://nope.invalid/x.jpg'),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
  });

  testWidgets('a custom "fallback" replaces the default for both the '
      'missing-url and the failed-load case', (tester) async {
    const custom = ValueKey('custom-fallback');
    await pump(
      tester,
      NetworkImageFallback(
        url: null,
        fallback: Container(key: custom, color: Colors.red),
      ),
    );
    expect(find.byKey(custom), findsOneWidget);
    expect(find.byIcon(Icons.person_rounded), findsNothing);

    await pump(
      tester,
      NetworkImageFallback(
        url: 'https://nope.invalid/x.jpg',
        fallback: Container(key: custom, color: Colors.red),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(custom), findsOneWidget);
  });
}
