import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mitra_partner_app/app.dart';
import 'package:mitra_partner_app/core/config/splash_duration.dart';
import 'package:mitra_partner_app/core/constants/app_strings.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/core/theme/app_theme.dart';
import 'package:mitra_partner_app/data/models/chat_models.dart';
import 'package:mitra_partner_app/data/repositories/chat_repository.dart';
import 'package:mitra_partner_app/data/repositories/partner_repository.dart';
import 'package:mitra_partner_app/features/home/view/home_screen.dart';

/// Phone sizes (logical px): small, mid-range, large.
const _sizes = [Size(320, 568), Size(360, 740), Size(412, 915)];

const _rahul = ChatPreview(
  id: 'rahul',
  name: 'Rahul',
  lastMessage: 'Call request • 2m',
  time: '2m',
  unreadCount: 1,
  isCallRequest: true,
);

/// (route, arguments, text that proves the screen rendered)
final _screens = <(String, Object?, String)>[
  (AppRoutes.splash, null, AppStrings.splashFooter),
  (AppRoutes.login, null, AppStrings.loginTitle),
  (AppRoutes.becomePartner, null, AppStrings.startRegistration),
  (AppRoutes.createProfile, null, AppStrings.displayName),
  (AppRoutes.identityVerification, null, AppStrings.verifyIdentity),
  (AppRoutes.uploadId, null, AppStrings.chooseYourId),
  (AppRoutes.selfieVerification, null, AppStrings.takeSelfie),
  (AppRoutes.applicationStatus, null, AppStrings.verificationInReview),
  (AppRoutes.home, HomeTab.home.index, AppStrings.readyForToday),
  (AppRoutes.home, HomeTab.chats.index, 'Karan'),
  (AppRoutes.chatDetails, _rahul, AppStrings.videoCallRequest),
  (AppRoutes.incomingCall, 'Rahul', AppStrings.incomingCallRequest),
  (AppRoutes.videoCall, 'Rahul', AppStrings.liveCallFooter),
  (AppRoutes.home, HomeTab.rewards.index, AppStrings.giftHistoryToday),
  (AppRoutes.payoutSummary, null, AppStrings.dailyPayoutSummary),
  (AppRoutes.home, HomeTab.me.index, AppStrings.verifiedPartner),
];

Widget _harness(String route, Object? args) => MultiRepositoryProvider(
  providers: [
    RepositoryProvider(create: (_) => PartnerRepository()),
    RepositoryProvider(create: (_) => ChatRepository()),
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

void main() {
  for (final size in _sizes) {
    for (var i = 0; i < _screens.length; i++) {
      final (route, args, marker) = _screens[i];
      testWidgets('screen ${i + 1} ($route) renders without overflow at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(_harness(route, args));
        await tester.pump(const Duration(seconds: 3));

        expect(find.textContaining(marker), findsWidgets);
        expect(tester.takeException(), isNull);

        // Dispose timers (splash delay, call clock).
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(hours: 2));
      });
    }
  }

  testWidgets('onboarding flow: splash to application status', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MitraPartnerApp(splashDuration: Duration.zero),
    );
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.loginTitle), findsOneWidget);

    await tester.enterText(find.byType(TextField), '9876543210');
    await tester.tap(find.text(AppStrings.quickLogin));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.startRegistration), findsOneWidget);

    await tester.ensureVisible(find.text(AppStrings.startRegistration));
    await tester.tap(find.text(AppStrings.startRegistration));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(AppStrings.continueLabel));
    await tester.tap(find.text(AppStrings.continueLabel));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.verifyIdentity), findsOneWidget);

    await tester.ensureVisible(find.text(AppStrings.startVerification));
    await tester.tap(find.text(AppStrings.startVerification));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(AppStrings.tapToUpload));
    await tester.tap(find.text(AppStrings.tapToUpload));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.idDocumentSelected), findsOneWidget);
    await tester.ensureVisible(find.text(AppStrings.continueLabel));
    await tester.tap(find.text(AppStrings.continueLabel));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.takeSelfie), findsOneWidget);

    await tester.tap(find.byKey(const Key('selfie-shutter')));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.verificationInReview), findsOneWidget);

    await tester.ensureVisible(find.text(AppStrings.viewSubmittedProfile));
    await tester.tap(find.text(AppStrings.viewSubmittedProfile));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.verifiedPartner), findsOneWidget);
  });

  testWidgets('login rejects an invalid mobile number', (tester) async {
    await tester.pumpWidget(_harness(AppRoutes.login, null));
    await tester.enterText(find.byType(TextField), '12345');
    await tester.tap(find.text(AppStrings.quickLogin));
    await tester.pump();
    expect(find.text(AppStrings.invalidMobile), findsOneWidget);
    expect(find.text(AppStrings.startRegistration), findsNothing);
  });

  testWidgets('dashboard toggle switches online and offline', (tester) async {
    await tester.pumpWidget(_harness(AppRoutes.home, HomeTab.home.index));
    await tester.pump();
    expect(find.text(AppStrings.youAreOnline), findsOneWidget);
    await tester.tap(find.text(AppStrings.youAreOnline));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.youAreOffline), findsOneWidget);
  });

  testWidgets('chat accept opens the live call and end returns', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(AppRoutes.home, HomeTab.chats.index));
    await tester.pump();
    await tester.tap(find.text('Rahul'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.accept));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text(AppStrings.liveCallFooter), findsOneWidget);

    await tester.tap(find.text(AppStrings.end));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text(AppStrings.liveCallFooter), findsNothing);
    // The request card is gone once accepted.
    expect(find.text(AppStrings.videoCallRequest), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
}
