import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/features/home/view/exit_app_dialog.dart';

void main() {
  late List<String> platformCalls;

  Future<void> open(WidgetTester tester) async {
    platformCalls = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        platformCalls.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showExitAppDialog(context),
              child: const Text('back'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('back'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the message with Yes and No', (tester) async {
    await open(tester);
    expect(find.byKey(const ValueKey('exit-app-dialog')), findsOneWidget);
    expect(find.text('Are you sure you want to exit the app?'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);
  });

  testWidgets('No closes the dialog and keeps the app open', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('exit-app-no')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exit-app-dialog')), findsNothing);
    expect(find.text('back'), findsOneWidget);
    expect(platformCalls, isNot(contains('SystemNavigator.pop')));
  });

  testWidgets('Yes closes the app', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('exit-app-yes')));
    await tester.pumpAndSettle();
    expect(platformCalls, contains('SystemNavigator.pop'));
  });
}
