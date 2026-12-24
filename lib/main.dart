import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/analytics/analytics_bloc_observer.dart';
import 'core/analytics/analytics_service.dart';
import 'core/crash/crash_reporter.dart';
import 'core/facebook/facebook_sdk_service.dart';
import 'core/notifications/onesignal_push_service.dart';
import 'core/widgets/looping_motion.dart';
import 'firebase_options.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

Future<void> main() async {
  // Anything thrown outside Flutter's own handlers ends up in Crashlytics.
  await runZonedGuarded<Future<void>>(
    _bootstrap,
    CrashReporter.recordZoneError,
  );
}

Future<void> _bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
  // Analytics must never stop the app from starting.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    AnalyticsService.instance.enable();
    // Firebase is up: Crashlytics and its global error handlers.
    await CrashReporter.init();
    await FacebookSdkService.init();
  } catch (e) {
    debugPrint('Firebase init failed: $e');
  }
  Bloc.observer = AnalyticsBlocObserver();
  OneSignalPushService.instance.init();
  final prefs = await SharedPreferences.getInstance();
  LoopingMotion.enabled = true;
  runApp(MitraApp(prefs: prefs));
  CrashReporter.runTestCrashIfRequested();
}
