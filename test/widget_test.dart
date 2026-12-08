import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mitra_partner_app/app.dart';
import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/config/splash_duration.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/core/theme/app_theme.dart';
import 'package:mitra_partner_app/data/models/chat_models.dart';
import 'package:mitra_partner_app/features/home/view/home_screen.dart';

import 'helpers/fake_api.dart';
import 'helpers/fake_socket.dart';

/// Phone sizes (logical px): small, mid-range, large.
const _sizes = [Size(320, 568), Size(360, 740), Size(412, 915)];

const _rahul = ChatPreview(
  id: 'c1',
  name: 'Rahul',
  lastMessage: 'Are you free for a video call?',
  time: '2m',
  unreadCount: 1,
  isCallRequest: true,
  isOnline: true,
);

/// (route, arguments, text that proves the screen rendered)
final _screens = <(String, Object?, String)>[
  (AppRoutes.splash, null, AppStrings.splashFooter),
  (AppRoutes.login, null, AppStrings.loginTitle),
  (AppRoutes.otp, '9876543210', AppStrings.enterOtp),
  (AppRoutes.becomePartner, null, AppStrings.startRegistration),
  (AppRoutes.createProfile, null, AppStrings.displayName),
  (AppRoutes.identityVerification, null, AppStrings.verifyIdentity),
  (AppRoutes.uploadId, null, AppStrings.chooseYourId),
  (AppRoutes.selfieVerification, null, AppStrings.takeSelfie),
  (AppRoutes.applicationStatus, null, AppStrings.verificationApproved),
  (AppRoutes.home, HomeTab.home.index, AppStrings.readyForToday),
  (AppRoutes.home, HomeTab.chats.index, 'Karan'),
  (AppRoutes.chatDetails, _rahul, AppStrings.videoCallRequest),
  (AppRoutes.home, HomeTab.rewards.index, AppStrings.giftHistory),
  (AppRoutes.payoutSummary, null, AppStrings.dailyPayoutSummary),
  (AppRoutes.home, HomeTab.me.index, AppStrings.verifiedPartner),
  (AppRoutes.wallet, null, AppStrings.availableBalance),
  (AppRoutes.payoutAccount, null, AppStrings.savePayoutDetails),
];

Widget _harness(
  AppDependencies deps,
  String route,
  Object? args,
) => MultiRepositoryProvider(
  providers: [
    RepositoryProvider.value(value: deps.auth),
    RepositoryProvider.value(value: deps.partners),
    RepositoryProvider.value(value: deps.chats),
    RepositoryProvider.value(value: deps.wallet),
    RepositoryProvider.value(value: deps.mediaPicker),
    RepositoryProvider.value(value: const SplashDuration(Duration(hours: 1))),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    onGenerateRoute: AppRouter.onGenerateRoute,
    onGenerateInitialRoutes: (_) => [
      AppRouter.onGenerateRoute(RouteSettings(name: route, arguments: args)),
    ],
  ),
);

void _setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Disposes timers (splash delay, OTP countdown, call clock).
Future<void> _teardown(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(hours: 2));
}

void main() {
  for (final size in _sizes) {
    for (var i = 0; i < _screens.length; i++) {
      final (route, args, marker) = _screens[i];
      testWidgets('screen ${i + 1} ($route) renders without overflow at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        _setSize(tester, size);
        final deps = await fakeDependencies(FakeApi());

        await tester.pumpWidget(_harness(deps, route, args));
        await tester.pump(const Duration(seconds: 3));

        expect(find.textContaining(marker), findsWidgets);
        expect(tester.takeException(), isNull);
        await _teardown(tester);
      });
    }
  }

  testWidgets('onboarding: OTP login through to the selfie step', (
    tester,
  ) async {
    _setSize(tester, const Size(412, 915));
    final api = FakeApi()
      ..partner = {
        '_id': 'p1',
        'name': 'Partner 3210',
        'languages': <String>[],
        'verificationStatus': 'not_submitted',
      };
    final image = createTempImage();
    final deps = await fakeDependencies(
      api,
      token: null,
      imagePath: image.path,
    );

    await tester.pumpWidget(
      MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
    );
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.loginTitle), findsOneWidget);

    await tester.enterText(find.byKey(const Key('mobile-field')), '9876543210');
    await tester.pump();
    expect(find.text('98765 43210'), findsOneWidget);
    await tester.tap(find.text(AppStrings.continueLabel));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.enterOtp), findsOneWidget);
    expect(find.textContaining('+91 98765 43210'), findsOneWidget);
    // Spaces are stripped and the country code added before the API call.
    expect(api.requests.last.data, {'phone': '+919876543210'});

    // A wrong code (pasted into the first box) is rejected inline.
    await tester.enterText(find.byKey(const Key('otp-box-0')), '000000');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Invalid or expired OTP'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('otp-box-0')), '123456');
    await tester.pumpAndSettle();
    expect(api.requests.last.data, {'phone': '+919876543210', 'otp': '123456'});
    expect(find.text(AppStrings.startRegistration), findsOneWidget);
    expect(deps.storage.token, 'test-token');

    await tester.ensureVisible(find.text(AppStrings.startRegistration));
    await tester.tap(find.text(AppStrings.startRegistration));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hindi'));
    await tester.enterText(find.byKey(const Key('age-field')), '25');
    await tester.pump();
    // Continue stays disabled with the preview video, videos and gallery
    // still missing, and says so once tapped.
    await tester.ensureVisible(find.byKey(const Key('preview-video-tile')));
    await tester.tap(find.byKey(const Key('preview-video-tile')));
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.ensureVisible(find.byKey(Key('video-slot-$i')));
      await tester.tap(find.byKey(Key('video-slot-$i')));
      await tester.pump();
    }
    await tester.ensureVisible(find.byKey(const Key('gallery-add-tile')));
    await tester.tap(find.byKey(const Key('gallery-add-tile')));
    await tester.pumpAndSettle();
    // The fake gallery picker fills every requested slot in one go.
    expect(find.text('5/5'), findsOneWidget);

    await tester.ensureVisible(find.text(AppStrings.continueLabel));
    // Saving here uploads 3 real files (preview video, videos, gallery),
    // which — like the selfie step below — needs the real event loop
    // rather than the test's fake clock.
    await tester.runAsync(() async {
      await tester.tap(find.text(AppStrings.continueLabel));
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(find.text(AppStrings.verifyIdentity), findsOneWidget);
    expect(api.paths('PATCH'), contains('/partners/me'));
    expect(api.paths('POST'), contains('/partners/me/preview-video'));
    expect(api.paths('POST'), contains('/partners/me/videos'));
    expect(api.paths('POST'), contains('/partners/me/assets'));

    await tester.ensureVisible(find.text(AppStrings.startVerification));
    await tester.tap(find.text(AppStrings.startVerification));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(AppStrings.tapToUpload));
    await tester.tap(find.text(AppStrings.tapToUpload));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose from gallery'));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.idDocumentSelected), findsOneWidget);
    await tester.ensureVisible(find.text(AppStrings.continueLabel));
    await tester.tap(find.text(AppStrings.continueLabel));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.takeSelfie), findsOneWidget);
    // The selfie upload is covered in api_test.dart: multipart file I/O
    // can't complete under the widget tester's fake clock.
    await _teardown(tester);
  });

  testWidgets('application status shows a submitted application', (
    tester,
  ) async {
    final api = FakeApi()
      ..partner = {
        '_id': 'p1',
        'name': 'Riya',
        'verificationStatus': 'in_review',
      };
    final deps = await fakeDependencies(api);
    await tester.pumpWidget(_harness(deps, AppRoutes.applicationStatus, null));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.verificationInReview), findsOneWidget);
    expect(find.text(AppStrings.pending), findsOneWidget);
    expect(find.text(AppStrings.done), findsNWidgets(2));
  });

  testWidgets('a saved session opens the dashboard', (tester) async {
    _setSize(tester, const Size(412, 915));
    final api = FakeApi();
    final deps = await fakeDependencies(api);
    await tester.pumpWidget(
      MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
    );
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.readyForToday), findsOneWidget);
    expect(find.textContaining('Riya'), findsWidgets);
    final auth = api.requests.first.headers['Authorization'];
    expect(auth, 'Bearer test-token');
    await _teardown(tester);
  });

  testWidgets('an expired token clears the session and returns to login', (
    tester,
  ) async {
    _setSize(tester, const Size(412, 915));
    final api = FakeApi();
    api.routes['GET /partners/me'] = (_) =>
        const FakeReply({'message': 'Invalid or expired token'}, status: 401);
    final deps = await fakeDependencies(api);
    await tester.pumpWidget(
      MitraPartnerApp(dependencies: deps, splashDuration: Duration.zero),
    );
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.loginTitle), findsOneWidget);
    expect(deps.storage.hasSession, isFalse);
    await _teardown(tester);
  });

  testWidgets('login rejects invalid numbers without calling the API', (
    tester,
  ) async {
    _setSize(tester, const Size(412, 915));
    final api = FakeApi();
    final deps = await fakeDependencies(api, token: null);
    await tester.pumpWidget(_harness(deps, AppRoutes.login, null));
    final field = find.byKey(const Key('mobile-field'));

    // Incomplete: Continue stays disabled; the keyboard's done key explains.
    await tester.enterText(field, '98765');
    await tester.pump();
    await tester.tap(find.text(AppStrings.continueLabel));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text(AppStrings.mobileIncomplete), findsOneWidget);

    // Complete but not a valid Indian mobile number.
    await tester.enterText(field, '1234567890');
    await tester.pump();
    expect(find.text(AppStrings.invalidMobileFor('India')), findsOneWidget);

    // Empty.
    await tester.enterText(field, '');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text(AppStrings.mobileRequired), findsOneWidget);

    expect(api.requests, isEmpty);
    expect(find.text(AppStrings.enterOtp), findsNothing);
  });

  testWidgets('login validates against the selected country', (tester) async {
    _setSize(tester, const Size(412, 915));
    final api = FakeApi();
    final deps = await fakeDependencies(api, token: null);
    await tester.pumpWidget(_harness(deps, AppRoutes.login, null));
    await tester.tap(find.byKey(const Key('country-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('United States'));
    await tester.pumpAndSettle();
    expect(find.text('+1'), findsOneWidget);

    // A pasted number with its country code keeps only the national part.
    await tester.enterText(
      find.byKey(const Key('mobile-field')),
      '+1 (212) 555-0123',
    );
    await tester.pump();
    expect(find.text('212 555 0123'), findsOneWidget);
    await tester.tap(find.text(AppStrings.continueLabel));
    await tester.pumpAndSettle();
    expect(api.requests.single.data, {'phone': '+12125550123'});
    expect(find.text(AppStrings.enterOtp), findsOneWidget);
    await _teardown(tester);
  });

  testWidgets('OTP boxes advance focus and Edit returns to login', (
    tester,
  ) async {
    _setSize(tester, const Size(412, 915));
    final api = FakeApi();
    final deps = await fakeDependencies(api, token: null);
    await tester.pumpWidget(_harness(deps, AppRoutes.login, null));
    await tester.enterText(find.byKey(const Key('mobile-field')), '9876543210');
    await tester.pump();
    await tester.tap(find.text(AppStrings.continueLabel));
    await tester.pumpAndSettle();

    EditableText box(int i) => tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(Key('otp-box-$i')),
        matching: find.byType(EditableText),
      ),
    );
    expect(box(0).focusNode.hasFocus, isTrue);
    await tester.enterText(find.byKey(const Key('otp-box-0')), '1');
    await tester.pump();
    expect(box(1).focusNode.hasFocus, isTrue);
    await tester.enterText(find.byKey(const Key('otp-box-1')), '2');
    await tester.pump();
    expect(box(2).focusNode.hasFocus, isTrue);
    // Verify stays disabled until all six digits are in.
    expect(api.paths('POST'), isNot(contains('/partners/auth/otp/verify')));

    await tester.tap(find.byKey(const Key('edit-number')));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.loginTitle), findsOneWidget);
    // The number is still there to correct.
    expect(find.text('98765 43210'), findsOneWidget);
    await _teardown(tester);
  });

  testWidgets('dashboard toggle goes online through the API', (tester) async {
    final api = FakeApi();
    final deps = await fakeDependencies(api);
    await tester.pumpWidget(_harness(deps, AppRoutes.home, 0));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.youAreOffline), findsOneWidget);
    await tester.tap(find.text(AppStrings.youAreOffline));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.youAreOnline), findsOneWidget);
    expect(api.isOnline, isTrue);
    await _teardown(tester);
  });

  testWidgets('dashboard toggle rolls back when the partner is not approved', (
    tester,
  ) async {
    final api = FakeApi();
    api.routes['POST /partners/availability'] = (_) => const FakeReply({
      'message': 'Partner is not approved yet',
    }, status: 403);
    final deps = await fakeDependencies(api);
    await tester.pumpWidget(_harness(deps, AppRoutes.home, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.youAreOffline));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.youAreOffline), findsOneWidget);
    expect(find.text('Partner is not approved yet'), findsOneWidget);
    await _teardown(tester);
  });

  testWidgets('dashboard shows a retry when loading fails', (tester) async {
    final api = FakeApi();
    api.routes['GET /partners/dashboard'] = (_) =>
        const FakeReply({'message': 'boom'}, status: 500);
    final deps = await fakeDependencies(api);
    await tester.pumpWidget(_harness(deps, AppRoutes.home, 0));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.retry), findsOneWidget);

    api.routes.remove('GET /partners/dashboard');
    api.routes.addAll(FakeApi().routes);
    await tester.tap(find.text(AppStrings.retry));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.callsCompleted), findsOneWidget);
    await _teardown(tester);
  });

  testWidgets('accepting a call request never starts a call', (tester) async {
    _setSize(tester, const Size(412, 915));
    final deps = await fakeDependencies(FakeApi());
    await tester.pumpWidget(_harness(deps, AppRoutes.home, HomeTab.chats.index));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rahul'));
    await tester.pumpAndSettle();
    expect(find.text('Hi 😊'), findsOneWidget);
    await tester.tap(find.text(AppStrings.accept));
    await tester.pumpAndSettle();
    // The card is dismissed; the user calls, and that rings as usual.
    expect(find.text(AppStrings.videoCallRequest), findsNothing);
    expect(find.text(AppStrings.mitraVideoCall), findsNothing);
    await _teardown(tester);
  });

  testWidgets('calls filter shows call history', (tester) async {
    _setSize(tester, const Size(412, 915));
    final deps = await fakeDependencies(FakeApi());
    await tester.pumpWidget(_harness(deps, AppRoutes.home, HomeTab.chats.index));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(AppStrings.filterCalls));
    await tester.pumpAndSettle();
    expect(find.textContaining(AppStrings.callCompleted), findsOneWidget);
    expect(find.text('Karan'), findsNothing);
    await _teardown(tester);
  });

  testWidgets('wallet withdrawal is requested', (tester) async {
    _setSize(tester, const Size(412, 915));
    final api = FakeApi();
    final deps = await fakeDependencies(api);
    await tester.pumpWidget(_harness(deps, AppRoutes.wallet, null));
    await tester.pumpAndSettle();
    expect(find.text('₹1250'), findsOneWidget);
    await tester.tap(find.text(AppStrings.withdraw));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '100');
    await tester.tap(find.text(AppStrings.requestWithdrawal));
    await tester.pumpAndSettle();
    expect(api.paths('POST'), contains('/partners/withdrawals'));
    expect(find.text(AppStrings.withdrawalRequested), findsOneWidget);
    await _teardown(tester);
  });

  Future<void> openLogoutDialog(WidgetTester tester) async {
    await tester.ensureVisible(find.text(AppStrings.logout));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.logout));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.logoutConfirm), findsOneWidget);
  }

  testWidgets('logout calls the API, clears the session and the stack', (
    tester,
  ) async {
    _setSize(tester, const Size(412, 915));
    final api = FakeApi();
    final socket = FakeSocketTransport();
    final deps = await fakeDependencies(api, socket: socket);
    await tester.pumpWidget(_harness(deps, AppRoutes.home, HomeTab.me.index));
    await tester.pumpAndSettle();
    await openLogoutDialog(tester);
    await tester.tap(find.byKey(const Key('logout-confirm')));
    await tester.pumpAndSettle();
    final logout = api.requests.singleWhere(
      (r) => r.path == '/partners/auth/logout',
    );
    expect(logout.method, 'POST');
    expect(logout.headers['Authorization'], startsWith('Bearer '));
    expect(find.text(AppStrings.loginTitle), findsOneWidget);
    expect(find.text(AppStrings.loggedOut), findsOneWidget);
    expect(deps.storage.hasSession, isFalse);
    // The chat socket closes with the signed-in shell.
    expect(socket.openedWith, ['test-token']);
    expect(socket.isConnected, isFalse);
    // Login is the only route left.
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    expect(navigator.canPop(), isFalse);
    await _teardown(tester);
  });

  testWidgets('cancelling logout keeps the partner signed in', (tester) async {
    _setSize(tester, const Size(412, 915));
    final api = FakeApi();
    final deps = await fakeDependencies(api);
    await tester.pumpWidget(_harness(deps, AppRoutes.home, HomeTab.me.index));
    await tester.pumpAndSettle();
    await openLogoutDialog(tester);
    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.logoutConfirm), findsNothing);
    expect(api.paths('POST'), isNot(contains('/partners/auth/logout')));
    expect(deps.storage.hasSession, isTrue);
    await _teardown(tester);
  });

  testWidgets('a failed logout shows the error and keeps the session', (
    tester,
  ) async {
    _setSize(tester, const Size(412, 915));
    final api = FakeApi();
    api.routes['POST /partners/auth/logout'] = (_) =>
        const FakeReply({'message': 'Logout failed'}, status: 400);
    final deps = await fakeDependencies(api);
    await tester.pumpWidget(_harness(deps, AppRoutes.home, HomeTab.me.index));
    await tester.pumpAndSettle();
    await openLogoutDialog(tester);
    await tester.tap(find.byKey(const Key('logout-confirm')));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.logoutConfirm), findsNothing);
    expect(find.text('Logout failed'), findsOneWidget);
    expect(find.text(AppStrings.myProfile), findsOneWidget);
    expect(deps.storage.hasSession, isTrue);
    await _teardown(tester);
  });
}
