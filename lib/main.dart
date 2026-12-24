import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'app.dart';
import 'core/analytics/analytics_bloc_observer.dart';
import 'core/analytics/analytics_service.dart';
import 'core/config/app_dependencies.dart';
import 'core/crash/crash_reporter.dart';
import 'core/facebook/facebook_sdk_service.dart';
import 'core/notifications/push_notification_service.dart';

Future<void> main() async {
  // Everything runs in one guarded zone so async errors reach Crashlytics.
  await runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
    // Firebase is initialised once inside; Crashlytics goes first so
    // start-up errors are captured.
    await CrashReporter.instance.init();
    await AnalyticsService.instance.init();
    await PushNotificationService.instance.init();
    unawaited(FacebookSdkService.init());
    Bloc.observer = AnalyticsBlocObserver();
    final dependencies = await AppDependencies.create();
    if (dependencies.auth.isLoggedIn) {
      PushNotificationService.instance.login(
        dependencies.auth.cachedPartner?.id,
      );
    }
    runApp(MitraPartnerApp(dependencies: dependencies));
    if (CrashReporter.testCrashRequested) {
      unawaited(CrashReporter.instance.runTestCrash());
    }
  }, CrashReporter.instance.handleZoneError);
}
