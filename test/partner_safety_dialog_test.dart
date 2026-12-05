import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/report_reason.dart';
import 'package:mitra_user_app/data/repositories/safety_repository.dart';
import 'package:mitra_user_app/features/home/home_actions.dart';
import 'package:mitra_user_app/features/partner_safety/view/block_partner_dialog.dart';
import 'package:mitra_user_app/features/partner_safety/view/partner_safety_sheet.dart';
import 'package:mitra_user_app/features/partner_safety/view/report_partner_dialog.dart';

class _FakeSafetyRepository extends Fake implements SafetyRepository {
  final List<(String, ReportReason, String?)> reportCalls = [];
  final List<String> blockCalls = [];
  Object? reportError;
  Object? blockError;

  @override
  Future<void> reportPartner({
    required String partnerId,
    required ReportReason reason,
    String? note,
  }) async {
    reportCalls.add((partnerId, reason, note));
    final e = reportError;
    if (e != null) throw e;
  }

  @override
  Future<void> blockPartner(String partnerId) async {
    blockCalls.add(partnerId);
    final e = blockError;
    if (e != null) throw e;
  }
}

Future<void> _pump(
  WidgetTester tester,
  _FakeSafetyRepository repo,
  Widget opener, {
  HomeActions? homeActions,
}) async {
  // A realistic phone-sized viewport: the Report dialog's reason list needs
  // more height than the default 800x600 test surface gives it.
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = const Size(1080, 2340);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<SafetyRepository>.value(value: repo),
        RepositoryProvider.value(value: homeActions ?? HomeActions()),
      ],
      child: MaterialApp(home: Scaffold(body: opener)),
    ),
  );
}

/// Opens the reason dropdown and picks [reason]. The dropdown's closed
/// display can show the same label text as the menu item once a reason is
/// already selected, so the actual menu entry (added last to the tree) is
/// what gets tapped.
Future<void> _selectReason(WidgetTester tester, ReportReason reason) async {
  await tester.tap(
    find.byKey(const ValueKey('report-partner-reason-dropdown')),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(reason.label).last);
  await tester.pumpAndSettle();
}

void main() {
  group('showReportPartnerDialog', () {
    Widget opener() => Builder(
      builder: (context) => TextButton(
        onPressed: () => showReportPartnerDialog(
          context,
          partnerId: 'p1',
          partnerName: 'Aanya',
        ),
        child: const Text('open'),
      ),
    );

    testWidgets(
      'shows friendly labels for every reason, never raw API values',
      (tester) async {
        final repo = _FakeSafetyRepository();
        await _pump(tester, repo, opener());
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('report-partner-reason-dropdown')),
        );
        await tester.pumpAndSettle();
        for (final reason in ReportReason.values) {
          expect(find.text(reason.label), findsWidgets);
          expect(find.text(reason.apiValue), findsNothing);
        }
      },
    );

    testWidgets('submit is disabled until a reason is picked', (tester) async {
      final repo = _FakeSafetyRepository();
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Report Aanya?'), findsOneWidget);
      // Via the PrimaryButton's InkWell onTap being null when disabled.
      Finder submitInkWell() => find.descendant(
        of: find.byKey(const ValueKey('report-partner-submit')),
        matching: find.byType(InkWell),
      );
      expect(
        submitInkWell().evaluate().single.widget,
        isA<InkWell>().having((w) => w.onTap, 'onTap', isNull),
      );

      await _selectReason(tester, ReportReason.spam);
      expect(
        submitInkWell().evaluate().single.widget,
        isA<InkWell>().having((w) => w.onTap, 'onTap', isNotNull),
      );
    });

    testWidgets('submits the picked reason, then closes', (tester) async {
      final repo = _FakeSafetyRepository();
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await _selectReason(tester, ReportReason.fakeProfile);
      await tester.tap(find.byKey(const ValueKey('report-partner-submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(repo.reportCalls, [('p1', ReportReason.fakeProfile, '')]);
      // Success toast shown, before it (and the dialog's close animation)
      // finish settling.
      expect(
        find.text('Thanks, our team will review this.'),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('report-partner-dialog')), findsNothing);
    });

    testWidgets('Other: the custom-reason field appears and is mandatory', (
      tester,
    ) async {
      final repo = _FakeSafetyRepository();
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('report-partner-note')), findsNothing);

      await _selectReason(tester, ReportReason.other);
      expect(find.byKey(const ValueKey('report-partner-note')), findsOneWidget);

      Finder submitInkWell() => find.descendant(
        of: find.byKey(const ValueKey('report-partner-submit')),
        matching: find.byType(InkWell),
      );
      expect(
        submitInkWell().evaluate().single.widget,
        isA<InkWell>().having((w) => w.onTap, 'onTap', isNull),
      );

      await tester.enterText(
        find.byKey(const ValueKey('report-partner-note')),
        'Pretending to be someone else entirely',
      );
      await tester.pump();
      expect(
        submitInkWell().evaluate().single.widget,
        isA<InkWell>().having((w) => w.onTap, 'onTap', isNotNull),
      );

      await tester.tap(find.byKey(const ValueKey('report-partner-submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(repo.reportCalls, [
        ('p1', ReportReason.other, 'Pretending to be someone else entirely'),
      ]);
      // Let the success toast and dialog-close animation finish, so the
      // toast's static overlay entry doesn't leak into a later test.
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('report-partner-dialog')), findsNothing);
    });

    testWidgets(
      'switching away from Other hides and clears the custom-reason field',
      (tester) async {
        final repo = _FakeSafetyRepository();
        await _pump(tester, repo, opener());
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        await _selectReason(tester, ReportReason.other);
        await tester.enterText(
          find.byKey(const ValueKey('report-partner-note')),
          'Some custom reason',
        );
        await tester.pump();

        await _selectReason(tester, ReportReason.spam);
        expect(find.byKey(const ValueKey('report-partner-note')), findsNothing);

        await _selectReason(tester, ReportReason.other);
        final noteField = tester.widget<TextField>(
          find.byKey(const ValueKey('report-partner-note')),
        );
        expect(noteField.controller!.text, isEmpty);
      },
    );

    testWidgets('a 409 shows "already reported" instead of a generic error', (
      tester,
    ) async {
      final repo = _FakeSafetyRepository()
        ..reportError = const ApiException(
          'You already have an open report against this partner',
          type: ApiErrorType.client,
          statusCode: 409,
        );
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await _selectReason(tester, ReportReason.spam);
      await tester.tap(find.byKey(const ValueKey('report-partner-submit')));
      await tester.pumpAndSettle();

      expect(find.text('Already reported'), findsOneWidget);
      expect(
        find.text('You already have an open report against this partner'),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('report-partner-already-close')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('report-partner-dialog')), findsNothing);
    });

    testWidgets('a non-409 failure shows an inline error and stays open', (
      tester,
    ) async {
      final repo = _FakeSafetyRepository()
        ..reportError = const ApiException(
          'No internet connection. Please check your network.',
          type: ApiErrorType.noConnection,
        );
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await _selectReason(tester, ReportReason.spam);
      await tester.tap(find.byKey(const ValueKey('report-partner-submit')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('report-partner-dialog')),
        findsOneWidget,
      );
      expect(
        find.text('No internet connection. Please check your network.'),
        findsOneWidget,
      );
    });

    testWidgets('Cancel closes without calling the API', (tester) async {
      final repo = _FakeSafetyRepository();
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('report-partner-cancel')));
      await tester.pumpAndSettle();

      expect(repo.reportCalls, isEmpty);
      expect(find.byKey(const ValueKey('report-partner-dialog')), findsNothing);
    });
  });

  group('showBlockPartnerDialog', () {
    Widget opener() => Builder(
      builder: (context) => TextButton(
        onPressed: () => showBlockPartnerDialog(
          context,
          partnerId: 'p1',
          partnerName: 'Aanya',
        ),
        child: const Text('open'),
      ),
    );

    testWidgets('Cancel closes without calling the API', (tester) async {
      final repo = _FakeSafetyRepository();
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Block Aanya?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('block-partner-cancel')));
      await tester.pumpAndSettle();

      expect(repo.blockCalls, isEmpty);
      expect(find.byKey(const ValueKey('block-partner-dialog')), findsNothing);
    });

    testWidgets('Block confirms, calls the API, toasts and closes', (
      tester,
    ) async {
      final repo = _FakeSafetyRepository();
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('block-partner-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(repo.blockCalls, ['p1']);
      // Success toast shown, before it (and the dialog's close animation)
      // finish settling.
      expect(find.text('Aanya is blocked'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('block-partner-dialog')), findsNothing);
    });

    testWidgets(
      'Block success notifies Home (via HomeActions) with the blocked '
      'partner id, so Discover drops them without a manual refresh',
      (tester) async {
        final homeActions = HomeActions();
        final blocked = <String>[];
        homeActions.attach(
          Object(),
          startCall: (_) {},
          loadedChats: () => const [],
          partnerBlocked: blocked.add,
        );
        final repo = _FakeSafetyRepository();
        await _pump(tester, repo, opener(), homeActions: homeActions);
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('block-partner-confirm')));
        await tester.pumpAndSettle();

        expect(repo.blockCalls, ['p1']);
        expect(blocked, ['p1']);
      },
    );

    testWidgets('a failure shows an inline error and stays open', (
      tester,
    ) async {
      final repo = _FakeSafetyRepository()
        ..blockError = const ApiException('Partner not found', statusCode: 404);
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('block-partner-confirm')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('block-partner-dialog')),
        findsOneWidget,
      );
      expect(find.text('Partner not found'), findsOneWidget);
    });
  });

  group('showPartnerSafetySheet', () {
    Widget opener() => Builder(
      builder: (context) => TextButton(
        onPressed: () => showPartnerSafetySheet(
          context,
          partnerId: 'p1',
          partnerName: 'Aanya',
        ),
        child: const Text('open'),
      ),
    );

    testWidgets('Report opens the sheet then the Report dialog', (
      tester,
    ) async {
      final repo = _FakeSafetyRepository();
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('partner-safety-sheet')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('partner-safety-report')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('partner-safety-sheet')), findsNothing);
      expect(find.text('Report Aanya?'), findsOneWidget);
    });

    testWidgets('Block opens the sheet then the Block dialog', (tester) async {
      final repo = _FakeSafetyRepository();
      await _pump(tester, repo, opener());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('partner-safety-block')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('partner-safety-sheet')), findsNothing);
      expect(find.text('Block Aanya?'), findsOneWidget);
    });
  });
}
