import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/app.dart';
import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/constants/app_colors.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/network/socket_events.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/core/theme/app_theme.dart';
import 'package:mitra_partner_app/core/utils/formatters.dart';
import 'package:mitra_partner_app/features/video_call/view/video_call_screen.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_call_engine.dart';
import 'helpers/fake_socket.dart';

Widget _walletHarness(
  AppDependencies deps, {
  String route = AppRoutes.wallet,
  Object? args,
}) => MultiRepositoryProvider(
  providers: [
    RepositoryProvider.value(value: deps.auth),
    RepositoryProvider.value(value: deps.partners),
    RepositoryProvider.value(value: deps.chats),
    RepositoryProvider.value(value: deps.wallet),
    RepositoryProvider.value(value: deps.mediaPicker),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    onGenerateRoute: AppRouter.onGenerateRoute,
    onGenerateInitialRoutes: (_) => [
      AppRouter.onGenerateRoute(RouteSettings(name: route, arguments: args)),
    ],
  ),
);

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
  group('1. Live call & gift earnings', () {
    testWidgets(
      'call:joined sends intervalSeconds=60 and call:earning_credited updates live indicator',
      (tester) async {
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

        socket.serverEmit(SocketEvents.callIncoming, {
          'callId': 'call-earn-1',
          'channel': 'call_call-earn-1',
          'caller': {'id': 'u1', 'name': 'Anjali', 'avatarUrl': null},
        });
        await _settle(tester);
        await tester.tap(find.byKey(const Key('call-accept')));
        await _settle(tester);

        expect(find.byType(VideoCallScreen), findsOneWidget);
        final joinedEmit = socket.emitted.singleWhere(
          (e) => e.$1 == SocketEvents.callJoined,
        );
        expect(joinedEmit.$2, {
          'callId': 'call-earn-1',
          'intervalSeconds': 60,
        });

        socket.serverEmit(SocketEvents.callEarningCredited, {
          'callId': 'call-earn-1',
          'amountDiamonds': 20,
          'amountInr': 1,
          'chunkSeconds': 60,
        });
        await _settle(tester);
        expect(find.byKey(const Key('live-call-earning')), findsOneWidget);
        expect(find.text('Earned ₹1'), findsOneWidget);

        socket.serverEmit(SocketEvents.callEarningCredited, {
          'callId': 'call-earn-1',
          'amountDiamonds': 20,
          'amountInr': 1.5,
          'chunkSeconds': 60,
        });
        await _settle(tester);
        expect(find.text('Earned ₹2.50'), findsOneWidget);

        await _teardown(tester);
      },
    );

    testWidgets(
      'gift:received shows popup once, deduplicates notification:new gift_received, and refreshes dashboard & gift screen using API bonusInr',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        num bonusTotalInr = 400;
        int giftsCount = 9;
        int giftDiamondsTotal = 800;
        List<Map<String, dynamic>> giftTxs = [
          {
            'id': 'g1',
            'giftId': 'rose',
            'label': 'Rose Gift',
            'emoji': '🌹',
            'valueDiamonds': 100,
            'bonusInr': 35,
            'from': {'id': 'u1', 'name': 'Rahul'},
            'createdAt': '2026-12-17T08:00:00Z',
          },
        ];

        final api = FakeApi();
        api.routes['GET /partners/gifts/summary'] = (_) => FakeReply({
          'date': '2026-12-17',
          'giftsCount': giftsCount,
          'giftDiamondsTotal': giftDiamondsTotal,
          'bonusTotalInr': bonusTotalInr,
        });
        api.routes['GET /partners/gifts'] = (_) => FakeReply({
          'page': 1,
          'limit': 20,
          'transactions': giftTxs,
        });

        final socket = FakeSocketTransport();
        final deps = await fakeDependencies(api, socket: socket);

        await tester.pumpWidget(
          MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
        );
        await tester.pumpAndSettle();

        // Dashboard shows Today's gift bonus card with API bonusTotalInr (no 50%).
        expect(find.text(AppStrings.todaysGiftBonus), findsOneWidget);
        expect(find.text('₹400'), findsOneWidget);
        expect(find.textContaining('50%'), findsNothing);

        final dashboardCallsBefore =
            api.paths('GET').where((p) => p == '/partners/dashboard').length;
        final giftSummaryCallsBefore =
            api.paths('GET').where((p) => p == '/partners/gifts/summary').length;

        // Live gift:received event updates popup + refreshes dashboard & gift screen.
        bonusTotalInr = 405;
        giftsCount = 10;
        giftDiamondsTotal = 810;
        giftTxs = [
          {
            'id': 'g2',
            'giftId': 'rose',
            'label': 'Rose Gift',
            'emoji': '🌹',
            'valueDiamonds': 10,
            'bonusInr': 5,
            'from': {'id': 'u1', 'name': 'Rahul'},
            'createdAt': '2026-12-17T10:00:00Z',
          },
          ...giftTxs,
        ];

        socket.serverEmit(SocketEvents.giftReceived, {
          'giftId': 'rose',
          'label': 'Rose Gift',
          'emoji': '🌹',
          'valueDiamonds': 10,
          'bonusInr': 5,
          'from': {'id': 'u1', 'name': 'Rahul'},
          'createdAt': '2026-12-17T10:00:00Z',
        });
        await _settle(tester);

        expect(find.byKey(const Key('gift-received-popup')), findsOneWidget);
        expect(find.text('Rahul sent 🌹 Rose Gift'), findsOneWidget);
        expect(find.text('+₹5'), findsOneWidget);
        expect(find.text('₹405'), findsOneWidget);

        // notification:new with type=gift_received must NOT show a duplicate popup/snackbar.
        socket.serverEmit(SocketEvents.notificationNew, {
          'type': 'gift_received',
          'title': '🌹 Rose Gift received',
          'body': '+₹5 from Rahul',
          'data': {'giftId': 'rose', 'bonusInr': 5, 'userId': 'u1'},
        });
        await _settle(tester);
        expect(find.text('+₹5 from Rahul'), findsNothing);
        expect(find.byKey(const Key('gift-received-popup')), findsOneWidget);

        expect(
          api.paths('GET').where((p) => p == '/partners/dashboard').length,
          greaterThan(dashboardCallsBefore),
        );
        expect(
          api.paths('GET').where((p) => p == '/partners/gifts/summary').length,
          greaterThan(giftSummaryCallsBefore),
        );

        // Switch to Rewards tab: shows API bonusInr (+₹35, +₹5) without 50%.
        await tester.tap(find.text(AppStrings.navRewards));
        await _settle(tester);
        expect(find.text('+₹35'), findsOneWidget);
        expect(find.text('+₹5'), findsWidgets);
        expect(find.textContaining('50%'), findsNothing);

        await _teardown(tester);
      },
    );
  });

  group('2 & 3. Wallet, transactions, and instant payout account states', () {
    testWidgets(
      'displays available, earned today, hides 0 pending, disables Withdraw via canWithdraw & shows whyNot, and lets partner withdraw right after adding payout details',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        Map<String, dynamic>? savedAccount;
        final api = FakeApi();
        api.routes['GET /partners/wallet'] = (_) => FakeReply({
          'availablePaise': 200600,
          'pendingPaise': 0,
          'earnedTodayPaise': 5000,
          'canWithdraw': savedAccount != null,
          if (savedAccount == null) 'whyNot': 'Add your payout details first',
        });
        api.routes['GET /partners/payout-account'] = (_) =>
            FakeReply({'account': savedAccount});
        api.routes['PUT /partners/payout-account'] = (r) {
          final body = Map<String, dynamic>.from(r.data as Map);
          savedAccount = {
            'method': body['method'],
            'maskedTo': 'UPI ••••okaxis',
            'hasPan': body['pan'] != null,
            'status': 'approved',
          };
          return FakeReply({'account': savedAccount});
        };
        api.routes['GET /partners/wallet/transactions'] = (_) => const FakeReply({
          'page': 1,
          'limit': 20,
          'transactions': [
            {
              'id': 'tx1',
              'type': 'call_pay',
              'amountPaise': 100,
              'label': 'Call pay',
              'createdAt': '2026-12-17T08:00:00Z',
            },
            {
              'id': 'tx2',
              'type': 'withdrawal',
              'amountPaise': -50000,
              'label': 'Withdrawal',
              'createdAt': '2026-12-16T08:00:00Z',
            },
          ],
        });

        final deps = await fakeDependencies(api);
        await tester.pumpWidget(_walletHarness(deps));
        await tester.pumpAndSettle();

        expect(find.text('₹2006'), findsOneWidget);
        expect(find.text('₹50'), findsOneWidget);
        expect(find.text(AppStrings.pendingLabel), findsNothing);
        expect(find.text(AppStrings.todayEarningsNote), findsOneWidget);
        expect(find.text('Add your payout details first'), findsOneWidget);

        // Withdraw button is disabled when canWithdraw == false.
        await tester.tap(find.text(AppStrings.withdraw));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.withdrawMoney), findsNothing);

        final creditText = tester.widget<Text>(find.text('+₹1'));
        expect(creditText.style?.color, AppColors.success);
        final debitText = tester.widget<Text>(find.text('-₹500'));
        expect(debitText.style?.color, AppColors.decline);

        // Open Payout Details from the link/card, save UPI, and withdraw right away.
        await tester.tap(find.text(AppStrings.addPayoutDetails));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.addPayoutDetailsPrompt), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, AppStrings.upiHint),
          'riya@okaxis',
        );
        await tester.pump();
        await tester.tap(find.text(AppStrings.savePayoutDetails));
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.statusApproved), findsOneWidget);
        expect(find.text('Pending Admin Approval'), findsNothing);
        expect(find.textContaining('wait for approval'), findsNothing);

        // Navigate back to Wallet: Withdraw is now enabled immediately!
        await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Add your payout details first'), findsNothing);

        await tester.tap(find.text(AppStrings.withdraw));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.withdrawMoney), findsOneWidget);

        await _teardown(tester);
      },
    );

    testWidgets(
      'editing approved details submits without re-approval dialog; rejection shows rejectReason & Update & Resubmit and saving clears it',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        Map<String, dynamic>? savedAccount = {
          'method': 'upi',
          'maskedTo': 'UPI ••••okaxis',
          'hasPan': false,
          'status': 'approved',
        };
        final api = FakeApi();
        api.routes['GET /partners/payout-account'] = (_) =>
            FakeReply({'account': savedAccount});
        api.routes['PUT /partners/payout-account'] = (r) {
          final body = Map<String, dynamic>.from(r.data as Map);
          savedAccount = {
            'method': body['method'],
            'maskedTo': body['method'] == 'upi'
                ? 'UPI ••••okaxis'
                : 'Bank ••••9012',
            if (body['accountHolder'] != null)
              'accountHolder': body['accountHolder'],
            if (body['ifsc'] != null) 'ifsc': body['ifsc'],
            'hasPan': body['pan'] != null,
            'status': 'approved',
            'rejectReason': null,
          };
          return FakeReply({'account': savedAccount});
        };

        final socket = FakeSocketTransport();
        final deps = await fakeDependencies(api, socket: socket);
        await tester.pumpWidget(
          _walletHarness(deps, route: AppRoutes.payoutAccount),
        );
        await tester.pumpAndSettle();

        // Status "approved": shows saved details with Edit option.
        expect(find.text(AppStrings.statusApproved), findsOneWidget);
        expect(find.text('UPI ••••okaxis'), findsOneWidget);
        expect(find.text('Pending Admin Approval'), findsNothing);

        // Editing an approved account submits directly with NO re-approval dialog.
        await tester.tap(find.text(AppStrings.editPayoutDetails));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, AppStrings.upiHint),
          'riya2@okaxis',
        );
        await tester.pump();
        await tester.ensureVisible(find.text(AppStrings.savePayoutDetails));
        await tester.tap(find.text(AppStrings.savePayoutDetails));
        await tester.pumpAndSettle();

        expect(find.textContaining('re-approval'), findsNothing);
        expect(find.text(AppStrings.statusApproved), findsOneWidget);

        // Admin rejects payout details during withdrawal check.
        savedAccount = {
          'method': 'upi',
          'maskedTo': 'UPI ••••okaxis',
          'hasPan': false,
          'status': 'rejected',
          'rejectReason': 'UPI handle invalid',
        };
        socket.serverEmit(SocketEvents.notificationNew, {
          'type': 'payout_account_rejected',
          'data': {'reason': 'UPI handle invalid'},
        });
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.statusRejected), findsOneWidget);
        expect(find.text('UPI handle invalid'), findsOneWidget);
        expect(find.text(AppStrings.payoutRejectedUpdatePrompt), findsOneWidget);
        expect(find.text(AppStrings.updateAndResubmit), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Resubmit via Bank account: clears rejection and restores approved state.
        await tester.tap(find.text('Bank account'));
        await tester.pumpAndSettle();
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Riya Sharma');
        await tester.enterText(fields.at(1), '123456789012');
        await tester.enterText(fields.at(2), 'HDFC0001234');
        await tester.pump();
        await tester.ensureVisible(find.text(AppStrings.updateAndResubmit));
        await tester.tap(find.text(AppStrings.updateAndResubmit));
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.statusApproved), findsOneWidget);
        expect(find.text('Bank ••••9012'), findsOneWidget);
        expect(find.text('UPI handle invalid'), findsNothing);

        await _teardown(tester);
      },
    );

    testWidgets(
      'direct open with existing approved account shows summary card and surfaces 400 error on edit',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final api = FakeApi();
        api.routes['GET /partners/payout-account'] = (_) => const FakeReply({
          'account': {
            'method': 'upi',
            'maskedTo': 'UPI ••••axis',
            'hasPan': false,
            'status': 'approved',
          },
        });
        api.routes['PUT /partners/payout-account'] = (_) => const FakeReply({
          'message': 'upiId is required for UPI payout',
        }, status: 400);

        final deps = await fakeDependencies(api);
        await tester.pumpWidget(
          _walletHarness(deps, route: AppRoutes.payoutAccount),
        );
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.statusApproved), findsOneWidget);
        expect(find.text('UPI ••••axis'), findsOneWidget);
        expect(find.text(AppStrings.savePayoutDetails), findsNothing);

        await tester.tap(find.text(AppStrings.editPayoutDetails));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, AppStrings.upiHint),
          'riya@okaxis',
        );
        await tester.pump();
        await tester.ensureVisible(find.text(AppStrings.savePayoutDetails));
        await tester.tap(find.text(AppStrings.savePayoutDetails));
        await tester.pumpAndSettle();

        expect(find.text('upiId is required for UPI payout'), findsWidgets);
        await _teardown(tester);
      },
    );
  });

  group('4 & 5. Withdrawal validation, Manual/RazorpayX modes, & notifications', () {
    testWidgets(
      'blocks < ₹500 and > available, handles 409 conflict, Manual requested, RazorpayX processing, Paid UTR copy, and Rejected refund',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        int availablePaise = 100000;
        int pendingPaise = 0;
        List<Map<String, dynamic>> requests = [];
        List<Map<String, dynamic>> txs = [];

        final api = FakeApi();
        api.routes['GET /partners/wallet'] = (_) => FakeReply({
          'availablePaise': availablePaise,
          'pendingPaise': pendingPaise,
          'earnedTodayPaise': 0,
          'canWithdraw': availablePaise >= 50000 && pendingPaise == 0,
          if (availablePaise < 50000) 'whyNot': 'Minimum withdrawal is ₹500',
          if (pendingPaise > 0)
            'whyNot': 'You already have a withdrawal request waiting',
        });
        api.routes['GET /partners/payout-account'] = (_) => const FakeReply({
          'account': {
            'method': 'bank',
            'maskedTo': 'Bank ••••9012',
            'accountHolder': 'Riya Sharma',
            'ifsc': 'HDFC0001234',
            'hasPan': true,
            'status': 'approved',
          },
        });
        api.routes['GET /partners/withdrawals'] = (_) => FakeReply({
          'page': 1,
          'limit': 20,
          'requests': requests,
        });
        api.routes['GET /partners/wallet/transactions'] = (_) => FakeReply({
          'page': 1,
          'limit': 20,
          'transactions': txs,
        });

        final socket = FakeSocketTransport();
        final deps = await fakeDependencies(api, socket: socket);
        await tester.pumpWidget(_walletHarness(deps));
        await tester.pumpAndSettle();

        // Open Withdraw sheet and test inline validation (< ₹500, > balance).
        await tester.tap(find.text(AppStrings.withdraw));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '200');
        await tester.tap(find.text(AppStrings.requestWithdrawal));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.minWithdrawalError), findsOneWidget);

        await tester.enterText(find.byType(TextField), '1500');
        await tester.tap(find.text(AppStrings.requestWithdrawal));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.exceedsBalanceError), findsOneWidget);

        // Valid Manual withdrawal.
        api.routes['POST /partners/withdrawals'] = (r) {
          final amt = (r.data as Map)['amountPaise'] as int;
          availablePaise -= amt;
          pendingPaise += amt;
          final req = {
            'id': 'w-manual',
            'amountPaise': amt,
            'status': 'requested',
            'payoutMode': 'manual',
            'payTo': {'method': 'bank', 'maskedTo': 'Bank ••••9012'},
            'requestedAt': '2026-12-17T08:00:00Z',
          };
          requests = [req];
          return FakeReply(req, status: 201);
        };

        await tester.enterText(find.byType(TextField), '500');
        await tester.tap(find.text(AppStrings.requestWithdrawal));
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.withdrawalRequested), findsOneWidget);
        expect(find.text(AppStrings.statusRequestedPending), findsOneWidget);
        final expectedTime = Formatters.dateTime(
          DateTime.parse('2026-12-17T08:00:00Z').toLocal(),
        );
        expect(find.text('Bank ••••9012 • $expectedTime'), findsWidgets);

        // Admin marks Paid via notification:new -> shows Paid ✓ + Copy UTR.
        final copied = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied.add((call.arguments as Map)['text'] as String);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        pendingPaise = 0;
        requests = [
          {
            'id': 'w-manual',
            'amountPaise': 50000,
            'status': 'paid',
            'payoutMode': 'razorpayx',
            'payTo': {'method': 'bank', 'maskedTo': 'Bank ••••9012'},
            'utr': 'UTR123456',
            'requestedAt': '2026-12-17T08:00:00Z',
            'processedAt': '2026-12-17T08:05:00Z',
          },
        ];
        socket.serverEmit(SocketEvents.notificationNew, {
          'type': 'withdrawal_paid',
        });
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.statusPaid), findsOneWidget);
        expect(find.text('UTR: UTR123456'), findsOneWidget);
        await tester.tap(find.text(AppStrings.copyUtr));
        await tester.pumpAndSettle();
        expect(copied, ['UTR123456']);

        // Valid withdrawal in RazorpayX Auto mode ("processing").
        availablePaise = 50000;
        api.routes['GET /partners/wallet'] = (_) => FakeReply({
          'availablePaise': availablePaise,
          'pendingPaise': pendingPaise,
          'earnedTodayPaise': 0,
          'canWithdraw': availablePaise >= 50000 && pendingPaise == 0,
        });
        api.routes['POST /partners/withdrawals'] = (r) {
          final amt = (r.data as Map)['amountPaise'] as int;
          availablePaise -= amt;
          pendingPaise += amt;
          final req = {
            'id': 'w-auto',
            'amountPaise': amt,
            'status': 'processing',
            'payoutMode': 'razorpayx',
            'payTo': {'method': 'bank', 'maskedTo': 'Bank ••••9012'},
            'requestedAt': '2026-12-17T09:00:00Z',
          };
          requests = [req, ...requests];
          return FakeReply(req, status: 201);
        };

        socket.serverEmit(SocketEvents.notificationNew, {
          'type': 'withdrawal_paid',
        });
        await tester.pumpAndSettle();

        await tester.tap(find.text(AppStrings.withdraw));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '500');
        await tester.tap(find.text(AppStrings.requestWithdrawal));
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.withdrawalProcessing), findsOneWidget);
        expect(find.text(AppStrings.statusProcessing), findsOneWidget);

        // Admin rejects withdrawal -> refunded + withdrawal_reversal in transactions.
        pendingPaise = 0;
        availablePaise = 50000;
        requests = [
          {
            'id': 'w-auto',
            'amountPaise': 50000,
            'status': 'rejected',
            'payoutMode': 'razorpayx',
            'payTo': {'method': 'bank', 'maskedTo': 'Bank ••••9012'},
            'rejectReason': 'IFSC mismatch',
            'requestedAt': '2026-12-17T09:00:00Z',
          },
        ];
        txs = [
          {
            'id': 'tx-rev',
            'type': 'withdrawal_reversal',
            'amountPaise': 50000,
            'label': 'Withdrawal reversal',
            'createdAt': '2026-12-17T09:10:00Z',
          },
        ];
        socket.serverEmit(SocketEvents.notificationNew, {
          'type': 'withdrawal_rejected',
          'data': {'reason': 'IFSC mismatch'},
        });
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.statusRejected), findsOneWidget);
        expect(find.text('IFSC mismatch'), findsOneWidget);
        expect(find.text(AppStrings.withdrawalRefundedNote), findsOneWidget);

        await tester.tap(find.text(AppStrings.transactions));
        await tester.pumpAndSettle();
        expect(find.text('Withdrawal reversal'), findsOneWidget);
        expect(find.text('+₹500'), findsOneWidget);

        // 409 Conflict from POST /partners/withdrawals refreshes wallet & withdrawals.
        api.routes['POST /partners/withdrawals'] = (_) => const FakeReply({
          'message': 'You already have a withdrawal request waiting',
        }, status: 409);
        final walletReadsBefore =
            api.paths('GET').where((p) => p == '/partners/wallet').length;
        final wdReadsBefore =
            api.paths('GET').where((p) => p == '/partners/withdrawals').length;
        await tester.tap(find.text(AppStrings.withdraw));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '500');
        await tester.tap(find.text(AppStrings.requestWithdrawal));
        await tester.pumpAndSettle();
        expect(
          find.text('You already have a withdrawal request waiting'),
          findsOneWidget,
        );
        expect(
          api.paths('GET').where((p) => p == '/partners/wallet').length,
          greaterThan(walletReadsBefore),
        );
        expect(
          api.paths('GET').where((p) => p == '/partners/withdrawals').length,
          greaterThan(wdReadsBefore),
        );

        await _teardown(tester);
      },
    );
  });
}
